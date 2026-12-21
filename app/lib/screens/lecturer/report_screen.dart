import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models.dart';
import '../../services/api_service.dart';
import '../../widgets/common.dart';

/// Attendance % per student from `GET /class/<id>/report`, plus CSV / Excel export.
class ReportScreen extends StatefulWidget {
  final String classId;
  final String className;
  const ReportScreen({super.key, required this.classId, required this.className});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late Future<Map<String, dynamic>> _report;
  bool _onlyFlagged = false;
  String? _exporting;

  @override
  void initState() {
    super.initState();
    _report = ApiService.report(widget.classId);
  }

  Future<void> _refresh() async {
    setState(() => _report = ApiService.report(widget.classId));
    await _report.catchError((_) => <String, dynamic>{});
  }

  Future<void> _export(String format) async {
    setState(() => _exporting = format);
    try {
      final (name, bytes) = await ApiService.export(widget.classId, format: format);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: '${widget.className} attendance',
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance report')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _report,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LoadingScreen(message: 'Loading report… (the server may take a minute to wake up)');
          }
          if (snap.hasError) {
            return EmptyState(icon: Icons.cloud_off, title: 'Could not load the report', subtitle: errorText(snap.error!));
          }
          final r = snap.data!;
          final total = asInt(r['totalSessions']);
          final threshold = asDouble(r['threshold'], 80);
          final students = (r['students'] as List).map(asMap).toList();
          final flagged = asInt(r['flaggedCount']);
          final shown = _onlyFlagged ? students.where((s) => s['flagged'] == true).toList() : students;
          final avg = students.isEmpty || total == 0
              ? 0.0
              : students.map((s) => asDouble(s['percent'])).reduce((a, b) => a + b) / students.length;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(widget.className, style: Theme.of(context).textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  _Stat(label: 'Sessions', value: '$total'),
                  _Stat(label: 'Students', value: '${students.length}'),
                  _Stat(label: 'Average', value: total == 0 ? '—' : '${avg.toStringAsFixed(0)}%'),
                  _Stat(label: 'Below ${threshold.toStringAsFixed(0)}%', value: '$flagged', alert: flagged > 0),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _exporting != null ? null : () => _export('csv'),
                      icon: _exporting == 'csv' ? const _Spinner() : const Icon(Icons.description_outlined),
                      label: const Text('Export CSV'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _exporting != null ? null : () => _export('xlsx'),
                      icon: _exporting == 'xlsx' ? const _Spinner() : const Icon(Icons.table_chart_outlined),
                      label: const Text('Export Excel'),
                    ),
                  ),
                ]),
              ),
              SectionHeader(
                'Students',
                trailing: FilterChip(
                  label: Text('Below ${threshold.toStringAsFixed(0)}% only'),
                  selected: _onlyFlagged,
                  onSelected: (v) => setState(() => _onlyFlagged = v),
                ),
              ),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No students to show.', textAlign: TextAlign.center),
                ),
              for (final s in shown)
                ListTile(
                  leading: Avatar(name: '${s['name']}'),
                  title: Text('${s['name']}'),
                  subtitle: Text('${s['studentId']} · ${s['attended']} / $total sessions'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (s['flagged'] == true)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 20),
                      ),
                    PercentChip(percent: asDouble(s['percent']), threshold: threshold, hasSessions: total > 0),
                  ]),
                ),
            ]),
          );
        },
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) =>
      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final bool alert;
  const _Stat({required this.label, required this.value, this.alert = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          color: alert ? Colors.red.shade50 : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(children: [
              Text(value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold, color: alert ? Colors.red.shade700 : null)),
              const SizedBox(height: 2),
              Text(label, style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}
