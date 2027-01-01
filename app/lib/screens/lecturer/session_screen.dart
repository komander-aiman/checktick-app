import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models.dart';
import '../../services/api_service.dart';
import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/mark_sheet.dart';

/// Shows the session QR (while it is valid) and the live attendance list.
class SessionScreen extends StatefulWidget {
  final String classId;
  final String className;
  final String sessionId;
  final String? initialQrData;

  const SessionScreen({
    super.key,
    required this.classId,
    required this.className,
    required this.sessionId,
    this.initialQrData,
  });

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  String? _qrData;
  Timer? _ticker;
  bool _ending = false;
  // Kept here because the countdown rebuilds this screen every second.
  late final _enrollments = DbService.enrollments(widget.classId);

  @override
  void initState() {
    super.initState();
    _qrData = widget.initialQrData;
    if (_qrData == null) {
      DbService.sessionQrData(widget.classId, widget.sessionId).then((v) {
        if (mounted) setState(() => _qrData = v);
      });
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _mark(String uid, String name, Object? record) => showMarkSheet(
        context,
        classId: widget.classId,
        sessionId: widget.sessionId,
        uid: uid,
        name: name,
        record: record,
      );

  Future<void> _end() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End session?'),
        content: const Text('Students will no longer be able to scan this QR code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End session')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _ending = true);
    try {
      await ApiService.endSession(widget.classId, widget.sessionId);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _ending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: DbService.ref('sessions/${widget.classId}/${widget.sessionId}').onValue,
      builder: (context, snap) {
        final raw = snap.data?.snapshot.value;
        if (raw == null) return const LoadingScreen();
        final session = SessionInfo.fromMap(widget.sessionId, asMap(raw));
        final left = Duration(milliseconds: session.expiresAt - DateTime.now().millisecondsSinceEpoch);
        final active = session.isActive;

        return Scaffold(
          appBar: AppBar(
            title: Text(widget.className, overflow: TextOverflow.ellipsis),
            actions: [
              if (active)
                TextButton(
                  onPressed: _ending ? null : _end,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('End'),
                ),
            ],
          ),
          body: StreamBuilder<Map<String, dynamic>>(
            stream: DbService.sessionAttendance(widget.classId, widget.sessionId),
            builder: (context, attSnap) {
              final all = attSnap.data ?? const <String, dynamic>{};
              final records = all.entries.where((e) => AttendanceStatus.of(e.value).attended).toList()
                ..sort((a, b) => asInt(asMap(b.value)['time']).compareTo(asInt(asMap(a.value)['time'])));
              final excused = all.entries.where((e) => AttendanceStatus.of(e.value) == AttendanceStatus.excused).toList()
                ..sort((a, b) => '${asMap(a.value)['name']}'.toLowerCase().compareTo('${asMap(b.value)['name']}'.toLowerCase()));
              return CustomScrollView(slivers: [
                SliverToBoxAdapter(
                  child: active
                      ? _QrPanel(qrData: _qrData, left: left, radius: session.radius)
                      : _ClosedPanel(session: session),
                ),
                SliverToBoxAdapter(
                  child: SectionHeader('Present (${records.length})',
                      trailing: active
                          ? const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Text('updates live'),
                            )
                          : null),
                ),
                if (records.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No one has checked in yet.', textAlign: TextAlign.center),
                    ),
                  )
                else
                  SliverList.separated(
                    itemCount: records.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = asMap(records[i].value);
                      final status = AttendanceStatus.of(records[i].value);
                      final scanned = r['distance'] != null;
                      return ListTile(
                        leading: Avatar(name: '${r['name'] ?? ''}'),
                        title: Text('${r['name'] ?? ''}'),
                        subtitle: Text([
                          '${r['studentId'] ?? ''}',
                          if (status == AttendanceStatus.late) status.label,
                          if (scanned) '${asDouble(r['distance']).toStringAsFixed(0)} m away',
                          if (r['manual'] == true) 'set by lecturer',
                          if (r['reason'] != null) '${r['reason']}',
                        ].join(' · ')),
                        trailing: scanned ? Text(formatMs(asInt(r['time']), timeFmt)) : null,
                        onTap: () => _mark(records[i].key, '${r['name'] ?? ''}', records[i].value),
                      );
                    },
                  ),
                if (excused.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SectionHeader('Excused (${excused.length})'),
                      for (final e in excused)
                        ListTile(
                          leading: Avatar(name: '${asMap(e.value)['name'] ?? ''}'),
                          title: Text('${asMap(e.value)['name'] ?? ''}'),
                          subtitle: Text([
                            '${asMap(e.value)['studentId'] ?? ''}',
                            if (asMap(e.value)['reason'] != null) '${asMap(e.value)['reason']}',
                          ].join(' · ')),
                          trailing: Icon(AttendanceStatus.excused.icon, color: AttendanceStatus.excused.color),
                          onTap: () => _mark(e.key, '${asMap(e.value)['name'] ?? ''}', e.value),
                        ),
                    ]),
                  ),
                if (attSnap.hasData)
                  SliverToBoxAdapter(
                    child: StreamBuilder<Map<String, dynamic>>(
                      stream: _enrollments,
                      builder: (context, enrolSnap) => enrolSnap.hasData
                          ? AbsentList(enrolled: enrolSnap.data!, records: all, active: active, onTap: _mark)
                          : const SizedBox.shrink(),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ]);
            },
          ),
        );
      },
    );
  }
}

/// Students who have no check-in for this session, or were marked absent. Tap to mark one by hand.
class AbsentList extends StatelessWidget {
  final Map<String, dynamic> enrolled;
  final Map<String, dynamic> records;
  final bool active;
  final void Function(String uid, String name, Object? record)? onTap;
  const AbsentList({super.key, required this.enrolled, required this.records, required this.active, this.onTap});

  @override
  Widget build(BuildContext context) {
    final missing = enrolled.entries.where((e) => AttendanceStatus.of(records[e.key]) == AttendanceStatus.absent).toList()
      ..sort((a, b) => '${asMap(a.value)['name']}'.toLowerCase().compareTo('${asMap(b.value)['name']}'.toLowerCase()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('${active ? 'Not checked in yet' : 'Absent'} (${missing.length})'),
      for (final s in missing)
        ListTile(
          leading: Avatar(name: '${asMap(s.value)['name'] ?? ''}'),
          title: Text('${asMap(s.value)['name'] ?? ''}'),
          subtitle: Text([
            '${asMap(s.value)['studentId'] ?? ''}',
            if (records[s.key] != null) attendanceText(records[s.key]),
          ].join(' · ')),
          trailing: onTap == null ? null : const Icon(Icons.edit_outlined, size: 20),
          onTap: onTap == null ? null : () => onTap!(s.key, '${asMap(s.value)['name'] ?? ''}', records[s.key]),
        ),
    ]);
  }
}

class _QrPanel extends StatelessWidget {
  final String? qrData;
  final Duration left;
  final int radius;
  const _QrPanel({required this.qrData, required this.left, required this.radius});

  @override
  Widget build(BuildContext context) {
    final mm = left.inMinutes.toString().padLeft(2, '0');
    final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    final size = MediaQuery.sizeOf(context).width.clamp(200.0, 420.0) - 64;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(blurRadius: 16, color: Colors.black12)],
          ),
          child: qrData == null
              ? SizedBox(width: size, height: size, child: const Center(child: CircularProgressIndicator()))
              : QrImageView(data: qrData!, size: size, backgroundColor: Colors.white),
        ),
        const SizedBox(height: 16),
        Text('$mm:$ss',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: left.inSeconds < 60 ? Colors.red.shade700 : null,
                fontFeatures: const [FontFeature.tabularFigures()])),
        Text('until this QR code expires · students must be within $radius m'),
      ]),
    );
  }
}

class _ClosedPanel extends StatelessWidget {
  final SessionInfo session;
  const _ClosedPanel({required this.session});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.all(16),
        child: ListTile(
          leading: const Icon(Icons.lock_clock),
          title: const Text('Session closed'),
          subtitle: Text('Started ${formatMs(session.startedAt)}\n'
              'Closed ${formatMs(session.expiresAt, timeFmt)} · radius ${session.radius} m'),
          isThreeLine: true,
        ),
      );
}
