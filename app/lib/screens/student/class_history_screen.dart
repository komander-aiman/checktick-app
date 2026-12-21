import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/db_service.dart';
import '../../widgets/common.dart';

/// A student's attendance history and percentage for one class.
class ClassHistoryScreen extends StatelessWidget {
  final String classId;
  final AppUser me;
  const ClassHistoryScreen({super.key, required this.classId, required this.me});

  Future<void> _leave(BuildContext context, ClassInfo cls) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Leave ${cls.name}?'),
        content: const Text('You will stop receiving sessions for this class. You can rejoin with the code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    if (ok != true) return;
    await DbService.leaveClass(me.uid, classId);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ClassInfo?>(
      stream: DbService.classStream(classId),
      builder: (context, clsSnap) {
        final cls = clsSnap.data;
        if (cls == null) return const LoadingScreen();
        return Scaffold(
          appBar: AppBar(
            title: Text(cls.name, overflow: TextOverflow.ellipsis),
            actions: [
              PopupMenuButton<String>(
                onSelected: (_) => _leave(context, cls),
                itemBuilder: (_) => const [PopupMenuItem(value: 'leave', child: Text('Leave class'))],
              ),
            ],
          ),
          body: StreamBuilder<List<SessionInfo>>(
            stream: DbService.sessions(classId),
            builder: (context, sessSnap) => StreamBuilder<Map<String, dynamic>>(
              stream: DbService.myAttendance(me.uid, classId),
              builder: (context, attSnap) {
                if (!sessSnap.hasData) return const Center(child: CircularProgressIndicator());
                final sessions = sessSnap.data!;
                final mine = attSnap.data ?? const {};
                final total = sessions.length;
                final attended = sessions.where((s) => mine.containsKey(s.id)).length;
                final pct = total == 0 ? 0.0 : 100 * attended / total;
                final low = total > 0 && pct < AppConfig.lowAttendancePercent;

                return ListView(children: [
                  _Summary(pct: pct, attended: attended, total: total, low: low, cls: cls),
                  const SectionHeader('Sessions'),
                  if (sessions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No sessions yet.', textAlign: TextAlign.center),
                    ),
                  for (final s in sessions) _sessionTile(s, mine[s.id]),
                  const SizedBox(height: 24),
                ]);
              },
            ),
          ),
        );
      },
    );
  }

  Widget _sessionTile(SessionInfo s, Object? record) {
    final present = record != null;
    if (s.isActive && !present) {
      return ListTile(
        leading: const Icon(Icons.qr_code_scanner, color: Colors.orange),
        title: Text(formatMs(s.startedAt)),
        subtitle: Text('Open until ${formatMs(s.expiresAt, timeFmt)} — scan now'),
      );
    }
    return ListTile(
      leading: Icon(present ? Icons.check_circle : Icons.cancel,
          color: present ? Colors.green.shade700 : Colors.red.shade400),
      title: Text(formatMs(s.startedAt)),
      subtitle: Text(present ? 'Present · checked in ${formatMs(asInt(asMap(record)['time']), timeFmt)}' : 'Absent'),
    );
  }
}

class _Summary extends StatelessWidget {
  final double pct;
  final int attended;
  final int total;
  final bool low;
  final ClassInfo cls;
  const _Summary({required this.pct, required this.attended, required this.total, required this.low, required this.cls});

  @override
  Widget build(BuildContext context) {
    final color = total == 0 ? Colors.grey : (low ? Colors.red.shade700 : Colors.green.shade700);
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          SizedBox(
            width: 88,
            height: 88,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: total == 0 ? 0 : pct / 100,
                strokeWidth: 8,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
              ),
              Center(
                child: Text(total == 0 ? '—' : '${pct.round()}%',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: color)),
              ),
            ]),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$attended of $total sessions attended', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text('Lecturer: ${cls.lecturerName}'),
              if (low) ...[
                const SizedBox(height: 8),
                Text('Below ${AppConfig.lowAttendancePercent.round()}% — you may be barred from the final exam.',
                    style: TextStyle(color: Colors.red.shade700)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
