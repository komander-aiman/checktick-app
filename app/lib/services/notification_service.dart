import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models.dart';

/// Local phone notifications triggered by Realtime Database changes (no FCM).
/// They fire while the app is open or in the background.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _subs = <StreamSubscription>[];
  static int _nextId = 1;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'checktick_attendance',
      'Attendance',
      channelDescription: 'Class sessions and attendance updates',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void> init() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> show(String title, String body) =>
      _plugin.show(id: _nextId++, title: title, body: body, notificationDetails: _details);

  /// Student: notify when a lecturer starts a session in a joined class, and
  /// when the student's attendance is recorded.
  static void watchStudent(String uid, List<String> classIds) {
    stop();
    final startedAfter = DateTime.now().millisecondsSinceEpoch;
    final db = FirebaseDatabase.instance;

    for (final classId in classIds) {
      String className = 'your class';
      db.ref('classes/$classId/name').get().then((s) => className = (s.value as String?) ?? className);

      _subs.add(db.ref('sessions/$classId').orderByChild('startedAt').startAt(startedAfter).onChildAdded.listen((e) {
        final m = asMap(e.snapshot.value);
        if (asInt(m['startedAt']) >= startedAfter) {
          show('Attendance is open', 'Your lecturer started a session for $className. Scan the QR code now.');
        }
      }, onError: (_) {}));

      final mine = db.ref('studentAttendance/$uid/$classId');
      void notify(DatabaseEvent e) {
        final m = asMap(e.snapshot.value);
        // markedAt: when a lecturer set it; time: when the student scanned.
        if (asInt(m['markedAt'] ?? m['time']) < startedAfter) return;
        final status = AttendanceStatus.of(m).label.toLowerCase().replaceFirst('mc', 'MC');
        show('Attendance recorded', 'You are marked $status for $className.');
      }

      _subs.add(mine.onChildAdded.listen(notify, onError: (_) {}));
      _subs.add(mine.onChildChanged.listen(notify, onError: (_) {}));
    }
  }

  static void stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }
}
