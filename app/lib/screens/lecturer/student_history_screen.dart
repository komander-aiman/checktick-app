import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/mark_sheet.dart';

/// Lecturer view: one student's present / absent record for every session of a class.
class StudentHistoryScreen extends StatefulWidget {
  final String classId;
  final String uid;
  final String name;
  final String studentId;
  const StudentHistoryScreen({
    super.key,
    required this.classId,
    required this.uid,
    required this.name,
    required this.studentId,
  });

  @override
  State<StudentHistoryScreen> createState() => _StudentHistoryScreenState();
}

class _StudentHistoryScreenState extends State<StudentHistoryScreen> {
  late final _sessions = DbService.sessions(widget.classId);
  late final _attendance = DbService.classAttendance(widget.classId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Student history')),
      body: StreamBuilder<List<SessionInfo>>(
        stream: _sessions,
        builder: (context, sessSnap) => StreamBuilder<Map<String, dynamic>>(
          stream: _attendance,
          builder: (context, attSnap) {
            final error = sessSnap.error ?? attSnap.error;
            if (error != null) {
              return EmptyState(icon: Icons.cloud_off, title: 'Could not load the history', subtitle: errorText(error));
            }
            // Wait for both, otherwise everyone would briefly look absent.
            if (!sessSnap.hasData || !attSnap.hasData) return const Center(child: CircularProgressIndicator());
            return StudentHistoryList(
              onTapSession: (s) => showMarkSheet(
                context,
                classId: widget.classId,
                sessionId: s.id,
                uid: widget.uid,
                name: widget.name,
                record: asMap(attSnap.data![s.id])[widget.uid],
              ),
              uid: widget.uid,
              name: widget.name,
              studentId: widget.studentId,
              sessions: sessSnap.data!,
              attendance: attSnap.data!,
            );
          },
        ),
      ),
    );
  }
}

class StudentHistoryList extends StatelessWidget {
  final String uid;
  final String name;
  final String studentId;
  final List<SessionInfo> sessions;

  /// sessionId -> uid -> record
  final Map<String, dynamic> attendance;
  final void Function(SessionInfo session)? onTapSession;
  const StudentHistoryList({
    super.key,
    required this.uid,
    required this.name,
    required this.studentId,
    required this.sessions,
    required this.attendance,
    this.onTapSession,
  });

  @override
  Widget build(BuildContext context) {
    final summary = AttendanceSummary.from(sessions, (id) => asMap(attendance[id])[uid]);
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Card(
        margin: const EdgeInsets.all(16),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: Avatar(name: name),
          title: Text(name),
          subtitle: Text('$studentId\nAttended ${summary.label}'),
          isThreeLine: true,
          trailing: PercentChip(
            percent: summary.percent,
            threshold: AppConfig.lowAttendancePercent,
            hasSessions: summary.hasSessions,
          ),
        ),
      ),
      const SectionHeader('Sessions · tap to change'),
      if (sessions.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('No sessions yet.', textAlign: TextAlign.center),
        ),
      for (final s in sessions) _tile(s),
    ]);
  }

  Widget _tile(SessionInfo s) {
    final record = asMap(attendance[s.id])[uid];
    final waiting = record == null && s.isActive;
    final status = AttendanceStatus.of(record);
    return ListTile(
      leading: waiting
          ? const Icon(Icons.hourglass_empty, color: Colors.orange)
          : Icon(status.icon, color: status.color),
      title: Text(formatMs(s.startedAt)),
      subtitle: Text(waiting ? 'Not checked in yet' : attendanceText(record)),
      trailing: onTapSession == null ? null : const Icon(Icons.edit_outlined, size: 20),
      onTap: onTapSession == null ? null : () => onTapSession!(s),
    );
  }
}
