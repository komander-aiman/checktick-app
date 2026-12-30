import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/db_service.dart';
import '../../widgets/common.dart';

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
  const StudentHistoryList({
    super.key,
    required this.uid,
    required this.name,
    required this.studentId,
    required this.sessions,
    required this.attendance,
  });

  @override
  Widget build(BuildContext context) {
    final total = sessions.length;
    final attended = sessions.where((s) => asMap(attendance[s.id]).containsKey(uid)).length;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Card(
        margin: const EdgeInsets.all(16),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: Avatar(name: name),
          title: Text(name),
          subtitle: Text('$studentId\n$attended of $total sessions attended'),
          isThreeLine: true,
          trailing: PercentChip(
            percent: total == 0 ? 0 : 100 * attended / total,
            threshold: AppConfig.lowAttendancePercent,
            hasSessions: total > 0,
          ),
        ),
      ),
      const SectionHeader('Sessions'),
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
    if (record != null) {
      return ListTile(
        leading: Icon(Icons.check_circle, color: Colors.green.shade700),
        title: Text(formatMs(s.startedAt)),
        subtitle: Text('Present · checked in ${formatMs(asInt(asMap(record)['time']), timeFmt)}'),
      );
    }
    return ListTile(
      leading: s.isActive
          ? const Icon(Icons.hourglass_empty, color: Colors.orange)
          : Icon(Icons.cancel, color: Colors.red.shade400),
      title: Text(formatMs(s.startedAt)),
      subtitle: Text(s.isActive ? 'Not checked in yet' : 'Absent'),
    );
  }
}
