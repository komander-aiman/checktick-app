import 'dart:math';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models.dart';

/// Reads and the few client-side writes on Firebase Realtime Database.
/// Sessions and attendance are written only by our API (see database.rules.json).
class DbService {
  static final _db = FirebaseDatabase.instance;

  static DatabaseReference ref(String path) => _db.ref(path);

  // ---------- classes ----------

  /// Class ids of a user (lecturer: classes they teach; student: classes joined).
  static Stream<List<String>> userClassIds(String uid) =>
      _db.ref('userClasses/$uid').onValue.map((e) => asMap(e.snapshot.value).keys.toList());

  static Stream<ClassInfo?> classStream(String classId) => _db.ref('classes/$classId').onValue.map((e) {
        final v = e.snapshot.value;
        return v == null ? null : ClassInfo.fromMap(classId, asMap(v));
      });

  static Future<ClassInfo?> getClass(String classId) async {
    final s = await _db.ref('classes/$classId').get();
    return s.value == null ? null : ClassInfo.fromMap(classId, asMap(s.value));
  }

  static String _newCode() {
    // No 0/O/1/I to avoid typos; starts with a letter.
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return letters[r.nextInt(letters.length)] +
        List.generate(5, (_) => chars[r.nextInt(chars.length)]).join();
  }

  static Future<ClassInfo> createClass({
    required AppUser lecturer,
    required String name,
    int radius = 50,
  }) async {
    final classId = _db.ref('classes').push().key!;
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = _newCode();
      final codeTaken = (await _db.ref('classCodes/$code').get()).exists;
      if (codeTaken) continue;
      await _db.ref().update({
        'classes/$classId': {
          'name': name.trim(),
          'code': code,
          'lecturerId': lecturer.uid,
          'lecturerName': lecturer.name,
          'radius': radius,
          'createdAt': ServerValue.timestamp,
        },
        'classCodes/$code': classId,
        'userClasses/${lecturer.uid}/$classId': true,
      });
      await FirebaseAnalytics.instance.logEvent(name: 'class_created');
      return ClassInfo(
        id: classId,
        name: name.trim(),
        code: code,
        lecturerId: lecturer.uid,
        lecturerName: lecturer.name,
        radius: radius,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
    }
    throw Exception('Could not generate a unique class code. Try again.');
  }

  /// Student joins with a class code. Returns the class that was joined.
  static Future<ClassInfo> joinClass(AppUser student, String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) throw Exception('Enter a class code.');
    final idSnap = await _db.ref('classCodes/$code').get();
    if (!idSnap.exists) throw Exception('No class found with code $code.');
    final classId = idSnap.value as String;
    final cls = await getClass(classId);
    if (cls == null) throw Exception('That class no longer exists.');
    await _db.ref().update({
      'enrollments/$classId/${student.uid}': {
        'name': student.name,
        'studentId': student.studentId,
        'joinedAt': ServerValue.timestamp,
      },
      'userClasses/${student.uid}/$classId': true,
    });
    await FirebaseAnalytics.instance.logEvent(name: 'class_joined');
    return cls;
  }

  static Future<void> leaveClass(String uid, String classId) => _db.ref().update({
        'enrollments/$classId/$uid': null,
        'userClasses/$uid/$classId': null,
      });

  // ---------- sessions & attendance ----------

  static Stream<List<SessionInfo>> sessions(String classId) =>
      _db.ref('sessions/$classId').onValue.map((e) => SessionInfo.listFrom(e.snapshot.value));

  static Stream<Map<String, dynamic>> enrollments(String classId) =>
      _db.ref('enrollments/$classId').onValue.map((e) => asMap(e.snapshot.value));

  /// Live attendance of one session: uid -> {name, studentId, time, distance}.
  static Stream<Map<String, dynamic>> sessionAttendance(String classId, String sessionId) =>
      _db.ref('attendance/$classId/$sessionId').onValue.map((e) => asMap(e.snapshot.value));

  /// All attendance for a class: sessionId -> uid -> record (lecturer only).
  static Stream<Map<String, dynamic>> classAttendance(String classId) =>
      _db.ref('attendance/$classId').onValue.map((e) => asMap(e.snapshot.value));

  /// A student's own check-ins for one class: sessionId -> {time, distance}.
  static Stream<Map<String, dynamic>> myAttendance(String uid, String classId) =>
      _db.ref('studentAttendance/$uid/$classId').onValue.map((e) => asMap(e.snapshot.value));

  /// The lecturer can re-open the QR of a running session (rules allow only them).
  static Future<String?> sessionQrData(String classId, String sessionId) async {
    final s = await _db.ref('sessionTokens/$sessionId/token').get();
    if (!s.exists) return null;
    return '{"app":"checktick","c":"$classId","s":"$sessionId","t":"${s.value}"}';
  }
}
