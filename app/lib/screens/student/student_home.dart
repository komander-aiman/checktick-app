import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/db_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/brand.dart';
import '../../widgets/common.dart';
import 'class_history_screen.dart';
import 'scan_screen.dart';

class StudentHome extends StatefulWidget {
  final AppUser me;
  const StudentHome({super.key, required this.me});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  late final Stream<List<String>> _classIds;
  StreamSubscription<List<String>>? _watch;
  List<String> _watched = const [];

  @override
  void initState() {
    super.initState();
    _classIds = DbService.userClassIds(widget.me.uid).asBroadcastStream();
    // Local notifications follow the classes the student has joined.
    _watch = _classIds.listen((ids) {
      final sorted = [...ids]..sort();
      if (!listEquals(sorted, _watched)) {
        _watched = sorted;
        NotificationService.watchStudent(widget.me.uid, sorted);
      }
    });
  }

  @override
  void dispose() {
    _watch?.cancel();
    NotificationService.stop();
    super.dispose();
  }

  Future<void> _joinClass() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join a class'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Class code', hintText: 'e.g. K7M2QX'),
          style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Join')),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty) return;
    try {
      final cls = await DbService.joinClass(widget.me, code);
      if (mounted) showSnack(context, 'Joined ${cls.name}.');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Check&Tick'),
        actions: [
          IconButton(tooltip: 'Join class', icon: const Icon(Icons.group_add_outlined), onPressed: _joinClass),
          ProfileButton(me: widget.me),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScanScreen())),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan attendance'),
      ),
      body: Column(
        children: [
          HomeHeader(me: widget.me),
          const SectionHeader('My classes'),
          Expanded(
            child: StreamBuilder<List<String>>(
              stream: _classIds,
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final ids = snap.data!;
                if (ids.isEmpty) {
                  return EmptyState(
                    icon: Icons.school_outlined,
                    title: 'You have not joined a class',
                    subtitle: 'Ask your lecturer for the class code, then tap the join button above.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                  itemCount: ids.length,
                  itemBuilder: (_, i) => _StudentClassCard(classId: ids[i], me: widget.me),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentClassCard extends StatelessWidget {
  final String classId;
  final AppUser me;
  const _StudentClassCard({required this.classId, required this.me});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ClassInfo?>(
      stream: DbService.classStream(classId),
      builder: (context, clsSnap) {
        final cls = clsSnap.data;
        if (cls == null) return const SizedBox.shrink();
        return StreamBuilder<List<SessionInfo>>(
          stream: DbService.sessions(classId),
          builder: (context, sessSnap) => StreamBuilder<Map<String, dynamic>>(
            stream: DbService.myAttendance(me.uid, classId),
            builder: (context, attSnap) {
              final sessions = sessSnap.data ?? const [];
              final mine = attSnap.data ?? const {};
              final summary = AttendanceSummary.from(sessions, (id) => mine[id]);
              final live = sessions.any((s) => s.isActive && !mine.containsKey(s.id));
              return ClassCard(
                classId: classId,
                name: cls.name,
                highlight: live,
                subtitle: Text(
                  live ? 'Attendance is open now — scan the QR!' : '${cls.lecturerName} · ${summary.label}',
                ),
                trailing: PercentChip(
                  percent: summary.percent,
                  threshold: AppConfig.lowAttendancePercent,
                  hasSessions: summary.hasSessions,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ClassHistoryScreen(classId: classId, me: me),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
