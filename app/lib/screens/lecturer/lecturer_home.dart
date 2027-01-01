import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../../services/db_service.dart';
import '../../widgets/brand.dart';
import '../../widgets/common.dart';
import 'class_details_screen.dart';

class LecturerHome extends StatelessWidget {
  final AppUser me;
  const LecturerHome({super.key, required this.me});

  Future<void> _createClass(BuildContext context) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create class'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Class name', hintText: 'e.g. ITT632 Cloud Computing - CS2405A'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      final cls = await DbService.createClass(lecturer: me, name: name);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Class created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Students join with this code:'),
              const SizedBox(height: 12),
              SelectableText(
                cls.code,
                style: Theme.of(ctx).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 4),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: cls.code)),
              child: const Text('Copy'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Check&Tick'),
        actions: [ProfileButton(me: me)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createClass(context),
        icon: const Icon(Icons.add),
        label: const Text('Create class'),
      ),
      body: Column(
        children: [
          HomeHeader(me: me),
          const SectionHeader('My classes'),
          Expanded(
            child: StreamBuilder<List<String>>(
              stream: DbService.userClassIds(me.uid),
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final ids = snap.data!;
                if (ids.isEmpty) {
                  return const EmptyState(
                    icon: Icons.class_outlined,
                    title: 'No classes yet',
                    subtitle: 'Create a class, then share its code with your students.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                  itemCount: ids.length,
                  itemBuilder: (_, i) => _LecturerClassCard(classId: ids[i], me: me),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LecturerClassCard extends StatelessWidget {
  final String classId;
  final AppUser me;
  const _LecturerClassCard({required this.classId, required this.me});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ClassInfo?>(
      stream: DbService.classStream(classId),
      builder: (context, snap) {
        final cls = snap.data;
        if (cls == null) return const SizedBox.shrink();
        return ClassCard(
          classId: classId,
          name: cls.name,
          subtitle: StreamBuilder<Map<String, dynamic>>(
            stream: DbService.enrollments(classId),
            builder: (_, s) => Text('Code ${cls.code} · ${s.data?.length ?? 0} students · ${cls.radius} m radius'),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ClassDetailsScreen(classId: classId, me: me),
            ),
          ),
        );
      },
    );
  }
}
