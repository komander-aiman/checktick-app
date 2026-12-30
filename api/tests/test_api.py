import io
import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app, haversine_m  # noqa: E402
from store import MemoryStore  # noqa: E402

CLASS_LAT, CLASS_LNG = 3.0697, 101.5037  # UiTM Shah Alam, roughly


class Clock:
    def __init__(self):
        self.t = 1_800_000_000.0

    def __call__(self):
        return self.t


def verify(token):
    # Test tokens look like "tok-<uid>".
    if not token.startswith("tok-"):
        raise ValueError("bad token")
    return token[4:]


@pytest.fixture
def env():
    store = MemoryStore({
        "classes": {"c1": {"name": "ITT632 Cloud", "code": "ABC123", "lecturerId": "lect",
                           "lecturerName": "Dr. L", "radius": 50}},
        "enrollments": {"c1": {
            "s1": {"name": "Alice", "studentId": "2023000001"},
            "s2": {"name": "Bob", "studentId": "2023000002"},
        }},
    })
    clock = Clock()
    app = create_app(store, verify, clock)
    return app.test_client(), store, clock


def auth(uid):
    return {"Authorization": f"Bearer tok-{uid}"}


def start(client, uid="lect", **extra):
    body = {"classId": "c1", "lat": CLASS_LAT, "lng": CLASS_LNG, **extra}
    return client.post("/session/start", json=body, headers=auth(uid))


def checkin(client, uid, qr, lat=CLASS_LAT, lng=CLASS_LNG):
    return client.post("/attendance/verify", json={"qrData": qr, "lat": lat, "lng": lng},
                       headers=auth(uid))


def test_health_needs_no_auth(env):
    client, *_ = env
    assert client.get("/health").json["ok"] is True


def test_auth_required(env):
    client, *_ = env
    assert client.post("/session/start", json={}).status_code == 401
    assert client.post("/session/start", json={}, headers={"Authorization": "Bearer nope"}).status_code == 401


def test_only_lecturer_can_start(env):
    client, *_ = env
    r = start(client, uid="s1")
    assert r.status_code == 403


def test_start_session_creates_expiring_token(env):
    client, store, clock = env
    r = start(client, durationMinutes=5)
    assert r.status_code == 201
    d = r.json
    assert d["expiresAt"] - d["startedAt"] == 5 * 60_000
    qr = json.loads(d["qrData"])
    assert qr["c"] == "c1" and qr["s"] == d["sessionId"]
    assert store.get(f"sessionTokens/{d['sessionId']}/token") == qr["t"]
    assert store.get(f"sessions/c1/{d['sessionId']}/radius") == 50


def test_checkin_success_and_duplicate(env):
    client, store, _ = env
    d = start(client).json
    r = checkin(client, "s1", d["qrData"], lat=CLASS_LAT + 0.0002)  # ~22 m away
    assert r.status_code == 201, r.json
    assert r.json["status"] == "present"
    assert store.get(f"attendance/c1/{d['sessionId']}/s1/name") == "Alice"
    assert store.get(f"studentAttendance/s1/c1/{d['sessionId']}") is not None
    assert checkin(client, "s1", d["qrData"]).json["error"] == "already_marked"


def test_checkin_rejects_out_of_range(env):
    client, store, _ = env
    d = start(client).json
    r = checkin(client, "s1", d["qrData"], lat=CLASS_LAT + 0.01)  # ~1.1 km away
    assert r.status_code == 403 and r.json["error"] == "out_of_range"
    assert store.get(f"attendance/c1/{d['sessionId']}") is None


def test_checkin_rejects_expired(env):
    client, _, clock = env
    d = start(client, durationMinutes=10).json
    clock.t += 10 * 60 + 1
    r = checkin(client, "s1", d["qrData"])
    assert r.status_code == 410 and r.json["error"] == "expired"


def test_checkin_rejects_forged_token(env):
    client, *_ = env
    d = start(client).json
    qr = json.loads(d["qrData"])
    qr["t"] = "guessed"
    assert checkin(client, "s1", json.dumps(qr)).json["error"] == "invalid_qr"
    assert checkin(client, "s1", "not json").json["error"] == "invalid_qr"


def test_checkin_rejects_not_enrolled(env):
    client, *_ = env
    d = start(client).json
    assert checkin(client, "stranger", d["qrData"]).json["error"] == "not_enrolled"


def test_end_session_stops_checkins(env):
    client, *_ = env
    d = start(client).json
    r = client.post("/session/end", json={"classId": "c1", "sessionId": d["sessionId"]}, headers=auth("lect"))
    assert r.status_code == 200
    assert checkin(client, "s1", d["qrData"]).json["error"] == "expired"


def test_radius_update_applies_to_new_sessions(env):
    client, store, _ = env
    r = client.put("/class/c1/radius", json={"radius": 200}, headers=auth("lect"))
    assert r.json["radius"] == 200
    assert client.put("/class/c1/radius", json={"radius": 5}, headers=auth("lect")).status_code == 400
    assert client.put("/class/c1/radius", json={"radius": 100}, headers=auth("s1")).status_code == 403
    d = start(client).json
    assert checkin(client, "s1", d["qrData"], lat=CLASS_LAT + 0.0015).status_code == 201  # ~167 m


def test_report_and_flags(env):
    client, _, clock = env
    for i in range(5):
        d = start(client).json
        checkin(client, "s1", d["qrData"])            # Alice: 5/5
        if i < 3:
            checkin(client, "s2", d["qrData"])        # Bob: 3/5 = 60 %
        clock.t += 3600
    r = client.get("/class/c1/report", headers=auth("lect")).json
    assert r["totalSessions"] == 5
    by_name = {s["name"]: s for s in r["students"]}
    assert by_name["Alice"]["percent"] == 100.0 and not by_name["Alice"]["flagged"]
    assert by_name["Bob"]["percent"] == 60.0 and by_name["Bob"]["flagged"]
    assert r["flaggedCount"] == 1
    assert client.get("/class/c1/report", headers=auth("s1")).status_code == 403


def test_export_csv_and_xlsx(env):
    client, *_ = env
    d = start(client).json
    checkin(client, "s1", d["qrData"])
    r = client.get("/class/c1/export", headers=auth("lect"))
    assert r.status_code == 200 and "attachment" in r.headers["Content-Disposition"]
    lines = r.data.decode("utf-8-sig").strip().splitlines()
    assert lines[0].startswith("Name,Student ID,")
    assert lines[1].startswith("Alice,2023000001,P,1,0,1,100.0")
    assert lines[2].startswith("Bob,2023000002,A,0,0,1,0.0,YES")

    r = client.get("/class/c1/export?format=xlsx", headers=auth("lect"))
    from openpyxl import load_workbook
    ws = load_workbook(io.BytesIO(r.data)).active
    assert ws["A2"].value == "Alice" and ws["C2"].value == "P"


def mark(client, session_id, status, uid="s2", by="lect", **extra):
    body = {"classId": "c1", "sessionId": session_id, "uid": uid, "status": status, **extra}
    return client.post("/attendance/mark", json=body, headers=auth(by))


def test_mark_creates_record_for_student_who_did_not_scan(env):
    client, store, clock = env
    sid = start(client).json["sessionId"]
    clock.t += 86_400  # works after the session has closed
    assert mark(client, sid, "excused", reason="  MC 12345 ").status_code == 200
    rec = store.get(f"attendance/c1/{sid}/s2")
    assert rec == {"name": "Bob", "studentId": "2023000002", "status": "excused", "reason": "MC 12345",
                   "manual": True, "time": int(clock.t * 1000), "markedAt": int(clock.t * 1000)}
    assert store.get(f"studentAttendance/s2/c1/{sid}/status") == "excused"
    # A later change without a reason clears the old one.
    mark(client, sid, "present")
    assert "reason" not in store.get(f"attendance/c1/{sid}/s2")


def test_mark_keeps_original_scan_details(env):
    client, store, clock = env
    d = start(client).json
    checkin(client, "s1", d["qrData"])
    scanned = store.get(f"attendance/c1/{d['sessionId']}/s1")
    clock.t += 60
    mark(client, d["sessionId"], "late", uid="s1")
    rec = store.get(f"attendance/c1/{d['sessionId']}/s1")
    assert (rec["time"], rec["distance"], rec["status"]) == (scanned["time"], scanned["distance"], "late")


def test_marked_absent_cannot_scan_again(env):
    client, store, _ = env
    d = start(client).json
    mark(client, d["sessionId"], "absent", uid="s1")
    r = checkin(client, "s1", d["qrData"])
    assert r.status_code == 409 and "absent" in r.json["message"]
    assert store.get(f"attendance/c1/{d['sessionId']}/s1/status") == "absent"


def test_mark_rejects_bad_requests(env):
    client, store, _ = env
    sid = start(client).json["sessionId"]
    assert mark(client, sid, "excused", by="s2").status_code == 403
    assert mark(client, sid, "holiday").status_code == 400
    assert mark(client, sid, "present", uid="").status_code == 400
    assert mark(client, sid, "present", uid="s1/name").status_code == 400
    assert mark(client, "", "present").status_code == 400
    assert mark(client, "nope", "present").json["error"] == "session_not_found"
    assert mark(client, sid, "present", uid="stranger").json["error"] == "not_enrolled"
    assert mark(client, sid, "excused", reason="x" * 201).status_code == 400
    assert mark(client, sid, "excused", reason=5).status_code == 400
    assert store.get(f"attendance/c1/{sid}") is None


def test_statuses_in_report_and_export(env):
    client, _, clock = env
    sids = []
    for _ in range(4):
        sids.append(start(client).json["sessionId"])
        clock.t += 3600
    for sid, status in zip(sids, ("present", "late", "excused", "absent")):
        mark(client, sid, status, reason="=1+1" if status == "excused" else "")
        mark(client, sid, "excused", uid="s1")
    r = client.get("/class/c1/report", headers=auth("lect")).json
    alice, bob = r["students"]
    assert (bob["attended"], bob["excused"], bob["countedSessions"], bob["percent"]) == (2, 1, 3, 66.7)
    assert bob["flagged"] and not alice["flagged"]  # all excused: nothing to flag
    assert [s["present"] for s in r["sessions"]] == [1, 1, 0, 0]

    csv_lines = client.get("/class/c1/export", headers=auth("lect")).data.decode("utf-8-sig").splitlines()
    assert csv_lines[1] == "Alice,2023000001,E,E,E,E,0,4,0,,"
    assert csv_lines[2] == "Bob,2023000002,P,L,E,A,2,1,3,66.7,YES"

    from openpyxl import load_workbook
    wb = load_workbook(io.BytesIO(client.get("/class/c1/export?format=xlsx", headers=auth("lect")).data))
    row = [c.value for c in wb["Reasons"][2]]
    assert row[0] == "Bob" and row[3:] == ["Excused", "=1+1"]
    assert wb["Reasons"]["E2"].data_type == "s"


def test_haversine():
    assert haversine_m(0, 0, 0, 0) == 0
    assert 110_000 < haversine_m(0, 0, 1, 0) < 112_000
