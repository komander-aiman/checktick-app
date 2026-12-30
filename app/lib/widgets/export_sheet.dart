import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api_service.dart';
import 'common.dart';

/// Opens the "Download attendance" panel: pick Excel or CSV, then save or share.
Future<void> showExportSheet(BuildContext context, {required String classId, required String className}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ExportSheet(classId: classId, className: className),
    );

class ExportSheet extends StatefulWidget {
  final String classId;
  final String className;
  const ExportSheet({super.key, required this.classId, required this.className});

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  static const _mimeTypes = {
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'csv': 'text/csv',
  };

  String _format = 'xlsx';
  bool _busy = false;
  // Shown inside the sheet, because a snack bar would be hidden behind it.
  String? _error;

  Future<void> _run({required bool share}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (name, bytes) = await ApiService.export(widget.classId, format: _format);
      if (!mounted) return;
      if (share) {
        final box = context.findRenderObject() as RenderBox?;
        final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
        final file = File('${(await getTemporaryDirectory()).path}/$name');
        await file.writeAsBytes(bytes, flush: true);
        await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: _mimeTypes[_format])],
          subject: '${widget.className} attendance',
          sharePositionOrigin: origin,
        ));
        if (mounted) Navigator.pop(context);
      } else {
        // The phone asks where to save, so no storage permission is needed.
        final saved = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: _mimeTypes[_format]!);
        if (saved == null || !mounted) return; // cancelled
        showSnack(context, 'Attendance saved as $name.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Download attendance', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('${widget.className}: every student and session, with percentages.'),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'xlsx', label: Text('Excel'), icon: Icon(Icons.table_chart_outlined)),
              ButtonSegment(value: 'csv', label: Text('CSV'), icon: Icon(Icons.description_outlined)),
            ],
            selected: {_format},
            onSelectionChanged: _busy ? null : (s) => setState(() => _format = s.first),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : () => _run(share: false),
            icon: const Icon(Icons.download),
            label: const Text('Save to phone'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _run(share: true),
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share'),
          ),
          if (_busy) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Preparing the file… (the server may take a minute to wake up)', textAlign: TextAlign.center),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ]),
      ),
    );
  }
}
