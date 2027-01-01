import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// Navy-to-purple panel with rounded bottom corners, used under the app bar.
class BrandHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const BrandHeader({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 24)});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: const BoxDecoration(
          gradient: AppColors.headerGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: child,
      );
}

/// Greeting at the top of the lecturer and student home screens.
class HomeHeader extends StatelessWidget {
  final AppUser me;
  const HomeHeader({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final id = me.isLecturer || me.studentId.isEmpty ? '' : ' · ${me.studentId}';
    return BrandHeader(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Welcome back,', style: text.bodyMedium?.copyWith(color: Colors.white70)),
        Text(me.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(20)),
          child: Text('${me.isLecturer ? 'Lecturer' : 'Student'}$id',
              style: text.labelMedium?.copyWith(color: AppColors.navy, fontWeight: FontWeight.bold)),
        ),
      ]),
    );
  }
}

/// A class on the home screens. Each class keeps its own badge colour.
class ClassCard extends StatelessWidget {
  final String classId;
  final String name;
  final Widget subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  /// Gold outline, used while attendance is open.
  final bool highlight;
  const ClassCard({
    super.key,
    required this.classId,
    required this.name,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
    this.highlight = false,
  });

  static const _badges = [AppColors.purple, AppColors.blue, AppColors.navy, Color(0xFF0B7A75), Color(0xFFA8326E)];

  @override
  Widget build(BuildContext context) {
    final color = _badges[classId.codeUnits.fold(0, (a, b) => a + b) % _badges.length];
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: highlight
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.gold, width: 2))
          : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}
