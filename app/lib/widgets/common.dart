import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../screens/profile_screen.dart';
import '../theme.dart';

final dateTimeFmt = DateFormat('EEE, d MMM yyyy · h:mm a');
final timeFmt = DateFormat('h:mm a');

String formatMs(int ms, [DateFormat? fmt]) =>
    (fmt ?? dateTimeFmt).format(DateTime.fromMillisecondsSinceEpoch(ms));

void showSnack(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.error : null,
    ));
}

extension AttendanceStatusStyle on AttendanceStatus {
  IconData get icon => switch (this) {
        AttendanceStatus.present => Icons.check_circle,
        AttendanceStatus.late => Icons.watch_later,
        AttendanceStatus.excused => Icons.medical_services,
        AttendanceStatus.absent => Icons.cancel,
      };

  Color get color => switch (this) {
        AttendanceStatus.present => Colors.green.shade700,
        AttendanceStatus.late => Colors.orange.shade800,
        AttendanceStatus.excused => Colors.blue.shade700,
        AttendanceStatus.absent => Colors.red.shade400,
      };
}

/// One line about a record, e.g. "Late · set by lecturer · Bus broke down".
String attendanceText(Object? record) {
  final m = asMap(record);
  final reason = '${m['reason'] ?? ''}';
  return [
    AttendanceStatus.of(record).label,
    // Only a scan has a distance; a manual record's time is when it was typed in.
    if (record != null && (m['manual'] != true || m['distance'] != null))
      'checked in ${formatMs(asInt(m['time']), timeFmt)}',
    if (m['manual'] == true) 'set by lecturer',
    if (reason.isNotEmpty) reason,
  ].join(' · ');
}

String errorText(Object e) => e.toString().replaceFirst('Exception: ', '');

class LoadingScreen extends StatelessWidget {
  final String? message;
  const LoadingScreen({super.key, this.message});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            if (message != null) ...[const SizedBox(height: 16), Text(message!)],
          ]),
        ),
      );
}

class Logo extends StatelessWidget {
  final double size;

  /// For use on the dark header.
  final bool light;
  const Logo({super.key, this.size = 72, this.light = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: light ? Colors.white : scheme.primary,
          borderRadius: BorderRadius.circular(size / 4),
          border: Border.all(color: AppColors.gold, width: 3),
        ),
        child: Icon(Icons.qr_code_2, color: light ? scheme.primary : scheme.onPrimary, size: size * 0.62),
      ),
      const SizedBox(height: 12),
      Text('Check&Tick',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: light ? Colors.white : scheme.primary)),
    ]);
  }
}

class Avatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double radius;
  const Avatar({super.key, required this.name, this.photoUrl, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return CircleAvatar(
      radius: radius,
      backgroundImage: photoUrl != null ? NetworkImage(photoUrl!) : null,
      child: photoUrl == null ? Text(initials, style: TextStyle(fontSize: radius * 0.7)) : null,
    );
  }
}

/// App-bar button that opens the profile screen.
class ProfileButton extends StatelessWidget {
  final AppUser me;
  const ProfileButton({super.key, required this.me});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(uid: me.uid))),
          child: Avatar(name: me.name, photoUrl: me.photoUrl, radius: 18),
        ),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ]),
        ),
      );
}

/// Coloured percentage chip: green at/above the threshold, red below.
class PercentChip extends StatelessWidget {
  final double percent;
  final double threshold;
  final bool hasSessions;
  const PercentChip({super.key, required this.percent, this.threshold = 80, this.hasSessions = true});

  @override
  Widget build(BuildContext context) {
    final low = hasSessions && percent < threshold;
    final color = !hasSessions ? Colors.grey : (low ? Colors.red.shade700 : Colors.green.shade700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(hasSessions ? '${percent.toStringAsFixed(percent % 1 == 0 ? 0 : 1)}%' : '—',
          style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionHeader(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        child: Row(children: [
          Expanded(
            child: Text(text.toUpperCase(),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary, letterSpacing: 0.8)),
          ),
          ?trailing,
        ]),
      );
}
