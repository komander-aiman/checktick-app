# Check&Tick Revamp (ITT632)

QR-code attendance app: a **Flutter** app (Android and iOS) and our own **Python Flask API** on Render.

```
checktick/
├── app/        Flutter app
├── api/        Flask API (in-house web service) + tests
├── firebase/   Realtime Database security rules
└── render.yaml Render deploy blueprint for the API
```

## Cloud services

| Service | Used for | Where in the code |
|---|---|---|
| Firebase Authentication | Register, login, password reset | `app/lib/services/auth_service.dart` |
| Firebase Realtime Database | Users, classes, sessions, attendance (live updates) | `app/lib/services/db_service.dart` |
| Cloudinary | Profile photos (unsigned upload preset) | `app/lib/services/cloudinary_service.dart` |
| Google ML Kit | QR scanning (`mobile_scanner` uses ML Kit barcode scanning on Android) | `app/lib/screens/student/scan_screen.dart` |
| Google Analytics for Firebase | Events: login, sign_up, class_created, session_started, attendance_checkin | throughout the services |
| **Our API (Flask on Render)** | Expiring QR tokens, GPS radius check, reports, CSV/Excel export | `api/app.py` |

Notifications are local phone notifications (`flutter_local_notifications`) triggered by database changes:
students are told when a session opens in one of their classes and when their attendance is recorded.

## How it stops cheating

* The QR code holds a random token that **only the API** creates and that **expires** (5–60 min, the lecturer picks).
* The phone sends the token + GPS to the API. The **API** computes the distance to where the lecturer started the
  session and rejects anything outside the class radius. Mock-location apps are rejected on the phone too.
* Security rules set `.write: false` on `sessions`, `sessionTokens`, `attendance` and `studentAttendance`, so the
  app cannot write attendance directly. Only the API (Firebase Admin SDK) can.

## API endpoints

All need `Authorization: Bearer <Firebase ID token>` except `/health`.

| Method | Endpoint | Body / query | Who | Does |
|---|---|---|---|---|
| GET | `/health` | | anyone | wake-up / health check |
| POST | `/session/start` | `{classId, lat, lng, durationMinutes}` | class lecturer | creates session + expiring QR token, returns `qrData` |
| POST | `/session/end` | `{classId, sessionId}` | class lecturer | closes the session early |
| POST | `/attendance/verify` | `{qrData, lat, lng}` | enrolled student | checks token, expiry, enrolment, duplicate, GPS radius; saves attendance |
| POST | `/attendance/mark` | `{classId, sessionId, uid, status, reason?}` | class lecturer | sets `present`, `late`, `excused` (MC) or `absent` by hand; excused sessions are not counted in the % |
| GET | `/class/<id>/report` | `?threshold=80` | class lecturer | % per student, flags anyone below 80% |
| GET | `/class/<id>/export` | `?format=csv` or `xlsx` | class lecturer | download attendance sheet (P/L/E/A per session) |
| PUT | `/class/<id>/radius` | `{radius}` (10–1000 m) | class lecturer | sets the allowed radius |

Errors return `{"ok": false, "error": "<code>", "message": "..."}` with codes such as
`invalid_qr`, `expired` (410), `out_of_range` (403), `not_enrolled` (403), `already_marked` (409).

## Setup

### 1. Firebase (Aiman)

1. Create a project at <https://console.firebase.google.com> (Spark / free plan).
2. **Authentication** → Sign-in method → enable **Email/Password**.
3. **Realtime Database** → Create database (e.g. Singapore `asia-southeast1`) → **Rules** tab → paste
   `firebase/database.rules.json` → Publish.
4. **Analytics** is turned on when you create the project (keep it on).
5. In `app/`, connect the Flutter app (this replaces the placeholder `lib/firebase_options.dart`):
   ```powershell
   dart pub global activate flutterfire_cli
   ```
   ```powershell
   flutterfire configure
   ```
6. Project settings → **Service accounts** → *Generate new private key*. That JSON is for the API only.
   **Never commit it** and never put it in the app.

### 2. Cloudinary (Syaamin)

1. Sign up free at <https://cloudinary.com>.
2. Settings → Upload → **Upload presets** → Add preset → Signing mode **Unsigned**, name it `checktick_unsigned`.
3. Put your cloud name in `app/lib/config.dart` (`CLOUDINARY_CLOUD_NAME`).

### 3. API on Render (Firdaus)

Run locally first:
```powershell
cd api
```
```powershell
python -m venv .venv; .\.venv\Scripts\Activate.ps1; pip install -r requirements.txt
```
```powershell
python -m pytest -q
```
```powershell
$env:FIREBASE_DATABASE_URL="https://<project>-default-rtdb.asia-southeast1.firebasedatabase.app"; $env:GOOGLE_APPLICATION_CREDENTIALS="serviceAccountKey.json"; python app.py
```

Deploy: push this folder to GitHub → Render → **New → Blueprint** → pick the repo (it reads `render.yaml`).
Set the two environment variables:
* `FIREBASE_DATABASE_URL` – the Realtime Database URL
* `FIREBASE_SERVICE_ACCOUNT` – paste the **whole** service-account JSON

Then set the Render URL as `API_BASE_URL` in `app/lib/config.dart`.
The free plan sleeps after ~15 min idle; open `https://<your-api>.onrender.com/health` a minute before the demo.
The app also pings `/health` on launch to start waking it.

### 4. Run the app

```powershell
cd app
```
```powershell
flutter run
```
Use a real phone for the demo: the camera and GPS matter. On an emulator, set a location in the emulator's
Extended controls. For a local API on the Android emulator use
`flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000`.

## Demo script (lecturer + student)

1. Register a **lecturer** account → Create class → note the 6-letter code.
2. On a second phone, register a **student** → Join class with the code.
3. Lecturer: open the class → set radius → **Start session** (10 min). The QR and countdown appear.
4. Student: **Scan attendance** → point at the QR → "You are marked present". The lecturer's list updates live
   and the student gets a notification.
5. Show a rejection: scan again (already checked in), or wait for expiry / move far away.
6. Lecturer: **Report** icon → percentages, red flags under 80% → **Export Excel** → share.

## Database layout

```
users/{uid}                            name, email, role, studentId, photoUrl
classes/{classId}                      name, code, lecturerId, lecturerName, radius, createdAt
classCodes/{code}                      classId
enrollments/{classId}/{uid}            name, studentId, joinedAt
userClasses/{uid}/{classId}            true
sessions/{classId}/{sessionId}         startedAt, expiresAt, lat, lng, radius, endedAt     (API only)
sessionTokens/{sessionId}              token, classId                                      (API only)
attendance/{classId}/{sessionId}/{uid} name, studentId, time, distance                     (API only)
studentAttendance/{uid}/{classId}/{sessionId}  time, distance                              (API only)
```

Records set by the lecturer also have `status`, `reason`, `manual` and `markedAt`. No `status` means present.
