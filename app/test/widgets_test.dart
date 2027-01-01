import 'package:check_tick/models.dart';
import 'package:check_tick/screens/auth/login_screen.dart';
import 'package:check_tick/screens/auth/register_screen.dart';
import 'package:check_tick/screens/lecturer/session_screen.dart';
import 'package:check_tick/screens/lecturer/student_history_screen.dart';
import 'package:check_tick/theme.dart';
import 'package:check_tick/widgets/campus_background.dart';
import 'package:check_tick/widgets/common.dart';
import 'package:check_tick/widgets/export_sheet.dart';
import 'package:check_tick/widgets/mark_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<bool> hidden(WidgetTester t) =>
      t.widgetList<EditableText>(find.byType(EditableText)).map((e) => e.obscureText).toList();

  testWidgets('login eye shows and hides the password', (t) async {
    await t.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(hidden(t), [false, true]);
    await t.tap(find.byTooltip('Show password'));
    await t.pump();
    expect(hidden(t), [false, false]);
    await t.tap(find.byTooltip('Hide password'));
    await t.pump();
    expect(hidden(t), [false, true]);
  });

  testWidgets('register has a separate eye for each password field', (t) async {
    t.view.physicalSize = const Size(1200, 3000);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: RegisterScreen()));
    expect(find.byTooltip('Show password'), findsNWidgets(2));
    await t.tap(find.byTooltip('Show password').first);
    await t.pump();
    expect(hidden(t).sublist(3), [false, true]);
  });

  testWidgets('student history lists present, absent and open sessions', (t) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SessionInfo session(String id, int expires) =>
        SessionInfo(id: id, startedAt: now - 60000, expiresAt: expires, radius: 50, ended: false);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StudentHistoryList(
          uid: 'u1',
          name: 'Ali',
          studentId: '2024',
          sessions: [session('open', now + 600000), session('b', now - 1), session('a', now - 1)],
          attendance: {
            'a': {'u1': {'time': now}},
            'b': {'u2': {'time': now}},
          },
        ),
      ),
    ));
    expect(find.textContaining('Attended 1 / 3 sessions'), findsOneWidget);
    expect(find.textContaining('Present'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Not checked in yet'), findsOneWidget);
  });

  testWidgets('absent list leaves out students who checked in', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AbsentList(
          enrolled: {'u1': {'name': 'Ali'}, 'u2': {'name': 'Siti'}, 'u3': {'name': 'Mei'}, 'u4': {'name': 'Raj'}},
          records: {'u1': {'time': 1}, 'u3': {'status': 'excused'}, 'u4': {'status': 'absent', 'manual': true}},
          active: false,
        ),
      ),
    ));
    expect(find.text('ABSENT (2)'), findsOneWidget);
    expect(find.text('Siti'), findsOneWidget);
    expect(find.text('Raj'), findsOneWidget);
    expect(find.text('Ali'), findsNothing);
    expect(find.text('Mei'), findsNothing);
  });

  test('excused sessions are left out of the percentage', () {
    SessionInfo s(String id) => SessionInfo(id: id, startedAt: 0, expiresAt: 0, radius: 50, ended: true);
    final records = <String, Object?>{
      'scan': {'time': 1}, // old records have no status
      'late': {'status': 'late'},
      'mc': {'status': 'excused'},
      'marked': {'status': 'absent'},
    };
    final sum = AttendanceSummary.from([for (final id in [...records.keys, 'missing']) s(id)], (id) => records[id]);
    expect((sum.attended, sum.excused, sum.counted, sum.percent), (2, 1, 4, 50.0));
    final allExcused = AttendanceSummary.from([s('mc')], (id) => records[id]);
    expect((allExcused.hasSessions, allExcused.percent), (false, 0.0));
  });

  test('attendance text shows a check-in time only for scans', () {
    expect(attendanceText({'time': 1, 'distance': 5}), startsWith('Present · checked in'));
    expect(attendanceText({'time': 1, 'status': 'excused', 'manual': true, 'reason': 'MC 1'}),
        'Excused (MC) · set by lecturer · MC 1');
    expect(attendanceText(null), 'Absent');
  });

  testWidgets('mark sheet starts from the current record and fits a small phone', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MarkSheet(
          classId: 'c',
          sessionId: 's',
          uid: 'u',
          name: 'Ali',
          record: {'status': 'excused', 'reason': 'MC 12345'},
        ),
      ),
    ));
    bool selected(String label) => t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
    expect(selected('Excused (MC)'), isTrue);
    expect(find.text('MC 12345'), findsOneWidget);
    expect(find.textContaining('will not count'), findsOneWidget);
    await t.tap(find.text('Late'));
    await t.pump();
    expect(selected('Late'), isTrue);
    expect(selected('Excused (MC)'), isFalse);
    expect(find.textContaining('will not count'), findsNothing);
  });

  testWidgets('every page has its own campus background', (t) async {
    await t.pumpWidget(MaterialApp(theme: buildAppTheme(), home: const LoginScreen()));
    expect(find.byType(CampusBackground), findsOneWidget);
    await t.ensureVisible(find.text('Register'));
    await t.tap(find.text('Register'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(CampusBackground), findsNWidgets(2)); // both pages, mid-transition
    await t.pumpAndSettle();
    expect(find.byType(CampusBackground), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('export sheet offers both formats, save and share', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ExportSheet(classId: 'c', className: 'ITT632'))));
    for (final label in ['Excel', 'CSV', 'Save to phone', 'Share']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
