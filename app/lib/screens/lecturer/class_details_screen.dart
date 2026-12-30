import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/api_service.dart';
import '../../services/db_service.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/export_sheet.dart';
import 'report_screen.dart';
import 'session_screen.dart';
import 'student_history_screen.dart';

class ClassDetailsScreen extends StatefulWidget {
  final String classId;
  final AppUser me;
  const ClassDetailsScreen({super.key, required this.classId, required this.me});

  @override
  State<ClassDetailsScreen> createState() => _ClassDetailsScreenState();
}

class _ClassDetailsScreenState extends State<ClassDetailsScreen> {
  bool _starting = false;

  Future<void> _startSession(ClassInfo cls) async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('QR code valid for'),
        children: [
          for (final m in [5, 10, 15, 30, 60])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('$m minutes${m == AppConfig.defaultSessionMinutes ? '  (default)' : ''}'),
              ),
            ),
        ],
      ),
    );
    if (minutes == null) return;
    setState(() => _starting = true);
    try {
      // The lecturer's position becomes the classroom centre for this session.
      final pos = await LocationService.current();
      final res = await ApiService.startSession(
        classId: cls.id,
        lat: pos.latitude,
        lng: pos.longitude,
        durationMinutes: minutes,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SessionScreen(
            classId: cls.id,
            className: cls.name,
            sessionId: res['sessionId'] as String,
            initialQrData: res['qrData'] as String,
          ),
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _editRadius(ClassInfo cls) async {
    double value = cls.radius.toDouble().clamp(10, 500);
    final radius = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Classroom radius'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${value.round()} m',
                style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
            Slider(
              value: value,
              min: 10,
              max: 500,
              divisions: 49,
              label: '${value.round()} m',
              onChanged: (v) => setLocal(() => value = v),
            ),
            const Text('Students must be within this distance of where you start the session. '
                'Indoors, GPS is often off by 10–30 m, so 40–80 m works well for a lecture hall.'),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, value.round()), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (radius == null) return;
    try {
      final saved = await ApiService.setRadius(cls.id, radius);
      if (mounted) showSnack(context, 'Radius set to $saved m. It applies to new sessions.');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ClassInfo?>(
      stream: DbService.classStream(widget.classId),
      builder: (context, snap) {
        final cls = snap.data;
        if (cls == null) return const LoadingScreen();
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(cls.name, overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  tooltip: 'Download attendance',
                  icon: const Icon(Icons.download),
                  onPressed: () => showExportSheet(context, classId: cls.id, className: cls.name),
                ),
                IconButton(
                  tooltip: 'Report',
                  icon: const Icon(Icons.insert_chart_outlined),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => ReportScreen(classId: cls.id, className: cls.name))),
                ),
              ],
              bottom: const TabBar(tabs: [Tab(text: 'History'), Tab(text: 'Students')]),
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _starting ? null : () => _startSession(cls),
              icon: _starting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.qr_code),
              label: Text(_starting ? 'Starting…' : 'Start session'),
            ),
            body: Column(children: [
              _InfoBar(cls: cls, onEditRadius: () => _editRadius(cls)),
              Expanded(
                child: TabBarView(children: [
                  _SessionsTab(cls: cls),
                  _StudentsTab(classId: cls.id),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _InfoBar extends StatelessWidget {
  final ClassInfo cls;
  final VoidCallback onEditRadius;
  const _InfoBar({required this.cls, required this.onEditRadius});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(children: [
        TextButton.icon(
          icon: const Icon(Icons.vpn_key_outlined, size: 18),
          label: Text('Code ${cls.code}', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5)),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: cls.code));
            showSnack(context, 'Class code copied.');
          },
        ),
        const Spacer(),
        TextButton.icon(
          icon: const Icon(Icons.radar, size: 18),
          label: Text('${cls.radius} m'),
          onPressed: onEditRadius,
        ),
      ]),
    );
  }
}

class _SessionsTab extends StatelessWidget {
  final ClassInfo cls;
  const _SessionsTab({required this.cls});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SessionInfo>>(
      stream: DbService.sessions(cls.id),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final sessions = snap.data!;
        if (sessions.isEmpty) {
          return const EmptyState(
            icon: Icons.event_available,
            title: 'No sessions yet',
            subtitle: 'Tap "Start session" in class to show a QR code for students to scan.',
          );
        }
        return StreamBuilder<Map<String, dynamic>>(
          stream: DbService.classAttendance(cls.id),
          builder: (context, att) {
            final attendance = att.data ?? {};
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: sessions.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final s = sessions[i];
                final present = asMap(attendance[s.id]).values.where((r) => AttendanceStatus.of(r).attended).length;
                return ListTile(
                  leading: Icon(s.isActive ? Icons.qr_code_2 : Icons.event_note,
                      color: s.isActive ? Colors.green.shade700 : null),
                  title: Text(formatMs(s.startedAt)),
                  subtitle: Text('$present present${s.isActive ? ' · open until ${formatMs(s.expiresAt, timeFmt)}' : ''}'),
                  trailing: s.isActive
                      ? const Chip(label: Text('LIVE'), visualDensity: VisualDensity.compact)
                      : const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SessionScreen(classId: cls.id, className: cls.name, sessionId: s.id),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _StudentsTab extends StatelessWidget {
  final String classId;
  const _StudentsTab({required this.classId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: DbService.enrollments(classId),
      builder: (context, enrolSnap) {
        if (!enrolSnap.hasData) return const Center(child: CircularProgressIndicator());
        final students = enrolSnap.data!.entries.toList()
          ..sort((a, b) => '${asMap(a.value)['name']}'.toLowerCase().compareTo('${asMap(b.value)['name']}'.toLowerCase()));
        if (students.isEmpty) {
          return const EmptyState(
            icon: Icons.group_outlined,
            title: 'No students yet',
            subtitle: 'Share the class code so students can join.',
          );
        }
        return StreamBuilder<List<SessionInfo>>(
          stream: DbService.sessions(classId),
          builder: (context, sessSnap) => StreamBuilder<Map<String, dynamic>>(
            stream: DbService.classAttendance(classId),
            builder: (context, attSnap) {
              final sessions = sessSnap.data ?? const <SessionInfo>[];
              final attendance = attSnap.data ?? {};
              return ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: students.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final uid = students[i].key;
                  final info = asMap(students[i].value);
                  final summary = AttendanceSummary.from(sessions, (id) => asMap(attendance[id])[uid]);
                  return ListTile(
                    leading: Avatar(name: '${info['name'] ?? ''}'),
                    title: Text('${info['name'] ?? ''}'),
                    subtitle: Text('${info['studentId'] ?? ''} · ${summary.label}'),
                    trailing: PercentChip(
                        percent: summary.percent,
                        threshold: AppConfig.lowAttendancePercent,
                        hasSessions: summary.hasSessions),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StudentHistoryScreen(
                          classId: classId,
                          uid: uid,
                          name: '${info['name'] ?? ''}',
                          studentId: '${info['studentId'] ?? ''}',
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
