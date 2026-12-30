import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api_service.dart';
import 'common.dart';

/// Lecturer panel to set one student's attendance for one session by hand.
Future<void> showMarkSheet(
  BuildContext context, {
  required String classId,
  required String sessionId,
  required String uid,
  required String name,
  required Object? record,
}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => MarkSheet(classId: classId, sessionId: sessionId, uid: uid, name: name, record: record),
    );

class MarkSheet extends StatefulWidget {
  final String classId;
  final String sessionId;
  final String uid;
  final String name;

  /// The current attendance record, or null when the student has none.
  final Object? record;
  const MarkSheet({
    super.key,
    required this.classId,
    required this.sessionId,
    required this.uid,
    required this.name,
    required this.record,
  });

  @override
  State<MarkSheet> createState() => _MarkSheetState();
}

class _MarkSheetState extends State<MarkSheet> {
  late AttendanceStatus _status = AttendanceStatus.of(widget.record);
  late final _reason = TextEditingController(text: '${asMap(widget.record)['reason'] ?? ''}');
  bool _busy = false;
  // Shown inside the sheet, because a snack bar would be hidden behind it.
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService.markAttendance(
        classId: widget.classId,
        sessionId: widget.sessionId,
        uid: widget.uid,
        status: _status,
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      showSnack(context, '${widget.name} marked ${_status.label.toLowerCase()}.');
      Navigator.pop(context);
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
        // Keeps the Save button above the keyboard.
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.name, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Set attendance for this session'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final s in AttendanceStatus.values)
              ChoiceChip(
                avatar: Icon(s.icon, color: s.color, size: 18),
                showCheckmark: false,
                label: Text(s.label),
                selected: _status == s,
                onSelected: _busy ? null : (_) => setState(() => _status = s),
              ),
          ]),
          if (_status == AttendanceStatus.excused) ...[
            const SizedBox(height: 8),
            const Text('This session will not count towards the student\'s percentage.'),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _reason,
            enabled: !_busy,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              hintText: 'e.g. MC number, phone battery died',
              helperText: 'The student can see this.',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ]),
      ),
    );
  }
}
