import 'package:check_tick/models.dart';
import 'package:check_tick/screens/auth/login_screen.dart';
import 'package:check_tick/screens/auth/register_screen.dart';
import 'package:check_tick/screens/lecturer/session_screen.dart';
import 'package:check_tick/screens/lecturer/student_history_screen.dart';
import 'package:check_tick/widgets/export_sheet.dart';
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
    expect(find.textContaining('1 of 3 sessions attended'), findsOneWidget);
    expect(find.textContaining('Present'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Not checked in yet'), findsOneWidget);
  });

  testWidgets('absent list leaves out students who checked in', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AbsentList(
          enrolled: {'u1': {'name': 'Ali'}, 'u2': {'name': 'Siti'}},
          present: {'u1': {'time': 1}},
          active: false,
        ),
      ),
    ));
    expect(find.text('ABSENT (1)'), findsOneWidget);
    expect(find.text('Siti'), findsOneWidget);
    expect(find.text('Ali'), findsNothing);
  });

  testWidgets('export sheet offers both formats, save and share', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ExportSheet(classId: 'c', className: 'ITT632'))));
    for (final label in ['Excel', 'CSV', 'Save to phone', 'Share']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
