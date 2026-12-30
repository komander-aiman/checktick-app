/// Realtime Database returns `Map<Object?, Object?>` (or a List when keys look
/// like array indexes). This turns either into a `Map<String, dynamic>`.
Map<String, dynamic> asMap(Object? value) {
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  if (value is List) {
    final out = <String, dynamic>{};
    for (var i = 0; i < value.length; i++) {
      if (value[i] != null) out['$i'] = value[i];
    }
    return out;
  }
  return {};
}

int asInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
double asDouble(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;

enum UserRole { lecturer, student }

class AppUser {
  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final String studentId;
  final String? photoUrl;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.studentId = '',
    this.photoUrl,
  });

  bool get isLecturer => role == UserRole.lecturer;

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) => AppUser(
        uid: uid,
        name: (m['name'] ?? '') as String,
        email: (m['email'] ?? '') as String,
        role: m['role'] == 'lecturer' ? UserRole.lecturer : UserRole.student,
        studentId: (m['studentId'] ?? '') as String,
        photoUrl: m['photoUrl'] as String?,
      );
}

class ClassInfo {
  final String id;
  final String name;
  final String code;
  final String lecturerId;
  final String lecturerName;
  final int radius;
  final int createdAt;

  const ClassInfo({
    required this.id,
    required this.name,
    required this.code,
    required this.lecturerId,
    required this.lecturerName,
    required this.radius,
    required this.createdAt,
  });

  factory ClassInfo.fromMap(String id, Map<String, dynamic> m) => ClassInfo(
        id: id,
        name: (m['name'] ?? '') as String,
        code: (m['code'] ?? '') as String,
        lecturerId: (m['lecturerId'] ?? '') as String,
        lecturerName: (m['lecturerName'] ?? '') as String,
        radius: asInt(m['radius'], 50),
        createdAt: asInt(m['createdAt']),
      );
}

class SessionInfo {
  final String id;
  final int startedAt;
  final int expiresAt;
  final int radius;
  final bool ended;

  const SessionInfo({
    required this.id,
    required this.startedAt,
    required this.expiresAt,
    required this.radius,
    required this.ended,
  });

  bool get isActive => !ended && DateTime.now().millisecondsSinceEpoch < expiresAt;

  factory SessionInfo.fromMap(String id, Map<String, dynamic> m) => SessionInfo(
        id: id,
        startedAt: asInt(m['startedAt']),
        expiresAt: asInt(m['expiresAt']),
        radius: asInt(m['radius'], 50),
        ended: m['endedAt'] != null,
      );

  /// Sessions of a class, newest first.
  static List<SessionInfo> listFrom(Object? value) {
    final list = asMap(value).entries.map((e) => SessionInfo.fromMap(e.key, asMap(e.value))).toList();
    list.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }
}

/// How one student did in one session.
enum AttendanceStatus {
  present('Present'),
  late('Late'),
  excused('Excused (MC)'),
  absent('Absent');

  final String label;
  const AttendanceStatus(this.label);

  /// Late students still attended.
  bool get attended => this == present || this == late;

  /// QR check-ins have no status, which means present. No record means absent.
  static AttendanceStatus of(Object? record) {
    if (record == null) return absent;
    final name = asMap(record)['status'];
    return values.firstWhere((s) => s.name == name, orElse: () => present);
  }
}

/// A student's totals for a class. Excused sessions do not count either way.
class AttendanceSummary {
  final int attended;
  final int excused;
  final int counted;
  const AttendanceSummary({required this.attended, required this.excused, required this.counted});

  /// [recordOf] returns the student's attendance record for a session id, or null.
  factory AttendanceSummary.from(List<SessionInfo> sessions, Object? Function(String sessionId) recordOf) {
    final statuses = sessions.map((s) => AttendanceStatus.of(recordOf(s.id))).toList();
    final excused = statuses.where((s) => s == AttendanceStatus.excused).length;
    return AttendanceSummary(
      attended: statuses.where((s) => s.attended).length,
      excused: excused,
      counted: sessions.length - excused,
    );
  }

  bool get hasSessions => counted > 0;
  double get percent => hasSessions ? 100 * attended / counted : 0;
  String get label => '$attended / $counted sessions${excused > 0 ? ' · $excused excused' : ''}';
}
