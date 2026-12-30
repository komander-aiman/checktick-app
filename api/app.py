"""Check&Tick in-house web service (Python Flask, hosted on Render).

Endpoints
  GET  /health                     wake-up / health check (no auth)
  POST /session/start              lecturer starts a session -> expiring QR token
  POST /session/end                lecturer ends a session early
  POST /attendance/verify          student check-in: QR token + GPS radius check
  POST /attendance/mark            lecturer sets present / late / excused / absent by hand
  GET  /class/<id>/report          attendance % per student, flags < 80 %
  GET  /class/<id>/export          CSV (default) or Excel (?format=xlsx)
  PUT  /class/<id>/radius          lecturer sets the allowed radius in metres

Every endpoint except /health needs "Authorization: Bearer <Firebase ID token>".

Database layout (Firebase Realtime Database)
  users/{uid}                       name, email, role, studentId, photoUrl
  classes/{classId}                 name, code, lecturerId, lecturerName, radius, createdAt
  classCodes/{code}                 classId
  enrollments/{classId}/{uid}       name, studentId, joinedAt
  userClasses/{uid}/{classId}       true
  sessions/{classId}/{sessionId}    startedAt, expiresAt, lat, lng, radius, endedAt?
  sessionTokens/{sessionId}         token, classId          (API only)
  attendance/{classId}/{sessionId}/{uid}   name, studentId, time, distance  (API writes)
  studentAttendance/{uid}/{classId}/{sessionId}  time, distance             (API writes)

Records set by the lecturer also have status, reason?, manual and markedAt, and
have no distance unless the student had scanned. No status means "present"; no
record means "absent". Excused sessions do not count towards a student's percentage.
"""
from __future__ import annotations

import csv
import hmac
import io
import json
import math
import os
import secrets
import time
from datetime import datetime, timedelta, timezone
from functools import wraps

from flask import Flask, Response, g, jsonify, request

DEFAULT_RADIUS_M = 50
MIN_RADIUS_M = 10
MAX_RADIUS_M = 1000
DEFAULT_SESSION_MINUTES = 10
MAX_SESSION_MINUTES = 180
LOW_ATTENDANCE_PERCENT = 80
STATUSES = ("present", "late", "excused", "absent")
STATUS_LETTERS = {"present": "P", "late": "L", "excused": "E", "absent": "A"}
MAX_REASON_LENGTH = 200
# Malaysia time, used only for the dates printed in exports.
EXPORT_TZ = timezone(timedelta(hours=8))


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Distance in metres between two GPS points."""
    r = 6_371_000
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def attendance_status(record: dict | None) -> str:
    if not record:
        return "absent"
    return record.get("status") or "present"


def _attended(record: dict | None) -> bool:
    return attendance_status(record) in ("present", "late")


def _valid_key(value: str) -> bool:
    """True if value is safe as a single database path segment."""
    return bool(value) and not any(c in value for c in "./#$[]")


def _number(body: dict, key: str, lo: float, hi: float) -> float:
    value = body.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ApiError(400, "bad_request", f"'{key}' must be a number")
    if not (lo <= value <= hi) or math.isnan(value):
        raise ApiError(400, "bad_request", f"'{key}' must be between {lo} and {hi}")
    return float(value)


def create_app(store, verify_token, clock=time.time) -> Flask:
    app = Flask(__name__)

    def now_ms() -> int:
        return int(clock() * 1000)

    # ---------- helpers ----------

    @app.errorhandler(ApiError)
    def _api_error(err: ApiError):
        return jsonify({"ok": False, "error": err.code, "message": err.message}), err.status

    def require_auth(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            header = request.headers.get("Authorization", "")
            if not header.startswith("Bearer "):
                raise ApiError(401, "unauthenticated", "Missing Firebase ID token")
            try:
                g.uid = verify_token(header[len("Bearer "):].strip())
            except Exception:
                raise ApiError(401, "unauthenticated", "Invalid or expired Firebase ID token")
            return fn(*args, **kwargs)

        return wrapper

    def json_body() -> dict:
        body = request.get_json(silent=True)
        if not isinstance(body, dict):
            raise ApiError(400, "bad_request", "Expected a JSON object body")
        return body

    def lecturer_class(class_id: str) -> dict:
        if not _valid_key(class_id):
            raise ApiError(400, "bad_request", "Invalid class id")
        cls = store.get(f"classes/{class_id}")
        if not cls:
            raise ApiError(404, "class_not_found", "Class not found")
        if cls.get("lecturerId") != g.uid:
            raise ApiError(403, "forbidden", "Only the lecturer of this class can do this")
        return cls

    def build_report(class_id: str, threshold: float) -> dict:
        sessions = store.get(f"sessions/{class_id}") or {}
        attendance = store.get(f"attendance/{class_id}") or {}
        students = store.get(f"enrollments/{class_id}") or {}
        session_ids = sorted(sessions.keys())
        total = len(session_ids)

        rows = []
        for uid, info in students.items():
            records = {sid: (attendance.get(sid) or {}).get(uid) for sid in session_ids}
            statuses = {sid: attendance_status(rec) for sid, rec in records.items()}
            attended = [sid for sid in session_ids if _attended(records[sid])]
            excused = sum(1 for st in statuses.values() if st == "excused")
            counted = total - excused
            percent = round(100 * len(attended) / counted, 1) if counted else 0.0
            rows.append({
                "uid": uid,
                "name": info.get("name", ""),
                "studentId": info.get("studentId", ""),
                "attended": len(attended),
                "attendedSessions": attended,
                "statuses": statuses,
                "reasons": {sid: rec["reason"] for sid, rec in records.items() if rec and rec.get("reason")},
                "excused": excused,
                "countedSessions": counted,
                "totalSessions": total,
                "percent": percent,
                "flagged": counted > 0 and percent < threshold,
            })
        rows.sort(key=lambda r: (r["name"].lower(), r["studentId"]))
        return {
            "classId": class_id,
            "totalSessions": total,
            "sessions": [
                {"sessionId": sid, "startedAt": sessions[sid].get("startedAt"),
                 "present": sum(1 for rec in (attendance.get(sid) or {}).values() if _attended(rec))}
                for sid in session_ids
            ],
            "threshold": threshold,
            "students": rows,
            "flaggedCount": sum(1 for r in rows if r["flagged"]),
        }

    # ---------- routes ----------

    @app.get("/")
    @app.get("/health")
    def health():
        return jsonify({"ok": True, "service": "checktick-api", "time": now_ms()})

    @app.post("/session/start")
    @require_auth
    def session_start():
        body = json_body()
        class_id = str(body.get("classId", ""))
        cls = lecturer_class(class_id)
        lat = _number(body, "lat", -90, 90)
        lng = _number(body, "lng", -180, 180)
        minutes = body.get("durationMinutes", DEFAULT_SESSION_MINUTES)
        minutes = _number({"durationMinutes": minutes}, "durationMinutes", 1, MAX_SESSION_MINUTES)

        started = now_ms()
        expires = started + int(minutes * 60_000)
        # Zero-padded start time first, so session keys sort by time in the database.
        session_id = f"{started:013d}-{secrets.token_hex(3)}"
        token = secrets.token_urlsafe(18)
        radius = cls.get("radius") or DEFAULT_RADIUS_M

        store.update({
            f"sessions/{class_id}/{session_id}": {
                "startedAt": started,
                "expiresAt": expires,
                "lat": lat,
                "lng": lng,
                "radius": radius,
            },
            f"sessionTokens/{session_id}": {"token": token, "classId": class_id},
        })
        qr_data = json.dumps({"app": "checktick", "c": class_id, "s": session_id, "t": token},
                             separators=(",", ":"))
        return jsonify({"ok": True, "classId": class_id, "sessionId": session_id,
                        "startedAt": started, "expiresAt": expires, "radius": radius,
                        "qrData": qr_data}), 201

    @app.post("/session/end")
    @require_auth
    def session_end():
        body = json_body()
        class_id = str(body.get("classId", ""))
        session_id = str(body.get("sessionId", ""))
        lecturer_class(class_id)
        session = store.get(f"sessions/{class_id}/{session_id}") if session_id else None
        if not session:
            raise ApiError(404, "session_not_found", "Session not found")
        ended = min(now_ms(), session["expiresAt"])
        store.update({
            f"sessions/{class_id}/{session_id}/expiresAt": ended,
            f"sessions/{class_id}/{session_id}/endedAt": ended,
        })
        return jsonify({"ok": True, "sessionId": session_id, "expiresAt": ended})

    @app.post("/attendance/verify")
    @require_auth
    def attendance_verify():
        body = json_body()
        # The app may send the raw QR text, or the three fields already parsed.
        if "qrData" in body:
            try:
                qr = json.loads(body["qrData"])
                class_id, session_id, token = str(qr["c"]), str(qr["s"]), str(qr["t"])
            except Exception:
                raise ApiError(400, "invalid_qr", "This is not a Check&Tick QR code")
        else:
            class_id = str(body.get("classId", ""))
            session_id = str(body.get("sessionId", ""))
            token = str(body.get("token", ""))
        lat = _number(body, "lat", -90, 90)
        lng = _number(body, "lng", -180, 180)

        stored = store.get(f"sessionTokens/{session_id}") if session_id and "/" not in session_id else None
        if (not stored or stored.get("classId") != class_id
                or not hmac.compare_digest(str(stored.get("token", "")), token)):
            raise ApiError(400, "invalid_qr", "This QR code is not valid")
        session = store.get(f"sessions/{class_id}/{session_id}")
        if not session:
            raise ApiError(400, "invalid_qr", "This QR code is not valid")
        if session.get("endedAt") or now_ms() >= session["expiresAt"]:
            raise ApiError(410, "expired", "This QR code has expired. Ask your lecturer for a new one.")

        student = store.get(f"enrollments/{class_id}/{g.uid}")
        if not student:
            raise ApiError(403, "not_enrolled", "You have not joined this class")
        existing = store.get(f"attendance/{class_id}/{session_id}/{g.uid}")
        if existing:
            if existing.get("manual"):
                raise ApiError(409, "already_marked",
                               f"Your lecturer has marked you {attendance_status(existing)} for this session")
            raise ApiError(409, "already_marked", "Your attendance is already recorded for this session")

        distance = haversine_m(session["lat"], session["lng"], lat, lng)
        radius = session.get("radius") or DEFAULT_RADIUS_M
        if distance > radius:
            raise ApiError(403, "out_of_range",
                           f"You are {distance:.0f} m from the classroom; the limit is {radius:.0f} m")

        when = now_ms()
        record = {"name": student.get("name", ""), "studentId": student.get("studentId", ""),
                  "time": when, "distance": round(distance, 1)}
        store.update({
            f"attendance/{class_id}/{session_id}/{g.uid}": record,
            f"studentAttendance/{g.uid}/{class_id}/{session_id}": {"time": when,
                                                                   "distance": round(distance, 1)},
        })
        return jsonify({"ok": True, "status": "present", "classId": class_id,
                        "className": (store.get(f"classes/{class_id}/name") or ""),
                        "sessionId": session_id, "time": when, "distance": round(distance, 1)}), 201

    @app.post("/attendance/mark")
    @require_auth
    def attendance_mark():
        body = json_body()
        class_id = str(body.get("classId", ""))
        session_id = str(body.get("sessionId", ""))
        uid = str(body.get("uid", ""))
        lecturer_class(class_id)
        if not _valid_key(session_id) or not _valid_key(uid):
            raise ApiError(400, "bad_request", "Invalid session or student id")
        status = body.get("status")
        if status not in STATUSES:
            raise ApiError(400, "bad_request", f"'status' must be one of: {', '.join(STATUSES)}")
        reason = body.get("reason") or ""
        if not isinstance(reason, str) or len(reason.strip()) > MAX_REASON_LENGTH:
            raise ApiError(400, "bad_request", f"'reason' must be text up to {MAX_REASON_LENGTH} characters")
        reason = reason.strip()
        if not store.get(f"sessions/{class_id}/{session_id}"):
            raise ApiError(404, "session_not_found", "Session not found")

        existing = store.get(f"attendance/{class_id}/{session_id}/{uid}") or {}
        # A student who left the class can still have an old record corrected.
        student = store.get(f"enrollments/{class_id}/{uid}") or existing
        if not student:
            raise ApiError(404, "not_enrolled", "This student is not in the class")

        when = now_ms()
        shared = {"time": existing.get("time") or when, "status": status, "manual": True, "markedAt": when}
        if "distance" in existing:  # keep the evidence of the original scan
            shared["distance"] = existing["distance"]
        if reason:
            shared["reason"] = reason
        store.update({
            f"attendance/{class_id}/{session_id}/{uid}": {
                "name": student.get("name", ""), "studentId": student.get("studentId", ""), **shared},
            f"studentAttendance/{uid}/{class_id}/{session_id}": shared,
        })
        return jsonify({"ok": True, "classId": class_id, "sessionId": session_id, "uid": uid,
                        "status": status})

    @app.get("/class/<class_id>/report")
    @require_auth
    def class_report(class_id):
        lecturer_class(class_id)
        try:
            threshold = float(request.args.get("threshold", LOW_ATTENDANCE_PERCENT))
        except ValueError:
            raise ApiError(400, "bad_request", "'threshold' must be a number")
        return jsonify({"ok": True, **build_report(class_id, threshold)})

    @app.get("/class/<class_id>/export")
    @require_auth
    def class_export(class_id):
        cls = lecturer_class(class_id)
        fmt = request.args.get("format", "csv").lower()
        if fmt not in ("csv", "xlsx"):
            raise ApiError(400, "bad_request", "format must be csv or xlsx")
        report = build_report(class_id, LOW_ATTENDANCE_PERCENT)

        def session_label(s):
            ts = s.get("startedAt") or 0
            return datetime.fromtimestamp(ts / 1000, EXPORT_TZ).strftime("%d/%m/%Y %H:%M")

        header = ["Name", "Student ID"] + [session_label(s) for s in report["sessions"]] + \
                 ["Attended", "Excused", "Sessions counted", "Attendance %", "Below 80%"]
        rows = []
        for st in report["students"]:
            marks = [STATUS_LETTERS[st["statuses"][s["sessionId"]]] for s in report["sessions"]]
            rows.append([st["name"], st["studentId"], *marks, st["attended"], st["excused"],
                         st["countedSessions"], st["percent"] if st["countedSessions"] else "",
                         "YES" if st["flagged"] else ""])

        safe_name = "".join(c if c.isalnum() else "_" for c in cls.get("name", "class")).strip("_") or "class"
        filename = f"{safe_name}_attendance.{fmt}"
        disposition = {"Content-Disposition": f'attachment; filename="{filename}"'}

        if fmt == "csv":
            buf = io.StringIO()
            writer = csv.writer(buf)
            writer.writerow(header)
            writer.writerows(rows)
            # BOM so Excel opens the UTF-8 file correctly.
            return Response("﻿" + buf.getvalue(), mimetype="text/csv", headers=disposition)

        from openpyxl import Workbook
        from openpyxl.styles import Font, PatternFill

        wb = Workbook()
        ws = wb.active
        ws.title = "Attendance"
        ws.append(header)
        for cell in ws[1]:
            cell.font = Font(bold=True)
        red = PatternFill("solid", fgColor="FFC7CE")
        for row in rows:
            ws.append(row)
            if row[-1] == "YES":
                for cell in ws[ws.max_row]:
                    cell.fill = red
        ws.column_dimensions["A"].width = 28
        ws.column_dimensions["B"].width = 16

        ws.append([])
        ws.append(["P = present, L = late, E = excused (MC), A = absent. Excused sessions are not counted."])
        reasons = wb.create_sheet("Reasons")
        reasons.append(["Name", "Student ID", "Session", "Status", "Reason"])
        for cell in reasons[1]:
            cell.font = Font(bold=True)
        for st in report["students"]:
            for s in report["sessions"]:
                sid = s["sessionId"]
                if sid in st["reasons"]:
                    reasons.append([st["name"], st["studentId"], session_label(s),
                                    st["statuses"][sid].capitalize(), st["reasons"][sid]])
                    # Free text: never let "=..." become a formula.
                    reasons.cell(reasons.max_row, 5).data_type = "s"
        for col, width in zip("ABCDE", (28, 16, 18, 12, 50)):
            reasons.column_dimensions[col].width = width
        out = io.BytesIO()
        wb.save(out)
        return Response(out.getvalue(), headers=disposition,
                        mimetype="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")

    @app.put("/class/<class_id>/radius")
    @require_auth
    def class_radius(class_id):
        lecturer_class(class_id)
        radius = _number(json_body(), "radius", MIN_RADIUS_M, MAX_RADIUS_M)
        radius = int(round(radius))
        store.set(f"classes/{class_id}/radius", radius)
        return jsonify({"ok": True, "classId": class_id, "radius": radius})

    return app


def _production_app() -> Flask:
    from store import FirebaseStore, firebase_token_verifier

    return create_app(FirebaseStore(), firebase_token_verifier)


if __name__ == "__main__":
    _production_app().run(host="0.0.0.0", port=int(os.environ.get("PORT", 5000)), debug=True)
