import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';

class ProfileScreen extends StatefulWidget {
  final String uid;
  const ProfileScreen({super.key, required this.uid});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _uploading = false;

  Future<void> _changePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 85);
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final url = await CloudinaryService.uploadProfilePhoto(picked.path, widget.uid);
      await AuthService.updateProfile(widget.uid, {'photoUrl': url});
      if (mounted) showSnack(context, 'Profile photo updated.');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _editName(AppUser me) async {
    final ctrl = TextEditingController(text: me.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.length < 2) return;
    await AuthService.updateProfile(me.uid, {'name': name});
  }

  Widget _photo(AppUser me) => Stack(
    children: [
      Avatar(name: me.name, photoUrl: me.photoUrl, radius: 56),
      Positioned(
        right: 0,
        bottom: 0,
        child: IconButton.filled(
          tooltip: 'Change photo',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.purple,
            side: const BorderSide(color: Colors.white),
          ),
          onPressed: _uploading ? null : _changePhoto,
          icon: _uploading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.camera_alt, size: 18),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: AuthService.profile(widget.uid),
      builder: (context, snap) {
        final me = snap.data;
        if (me == null) return const LoadingScreen();
        return Scaffold(
          appBar: AppBar(title: const Text('Profile')),
          body: ListView(
            children: [
              BrandHeader(
                child: Column(
                  children: [
                    _photo(me),
                    const SizedBox(height: 12),
                    Text(
                      me.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Chip(
                      label: Text(me.isLecturer ? 'Lecturer' : 'Student'),
                      backgroundColor: AppColors.gold,
                      side: BorderSide.none,
                      labelStyle: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.person_outline),
                            title: const Text('Name'),
                            subtitle: Text(me.name),
                            trailing: const Icon(Icons.edit, size: 18),
                            onTap: () => _editName(me),
                          ),
                          ListTile(
                            leading: const Icon(Icons.email_outlined),
                            title: const Text('Email'),
                            subtitle: Text(me.email),
                          ),
                          if (!me.isLecturer)
                            ListTile(
                              leading: const Icon(Icons.badge_outlined),
                              title: const Text('Student ID'),
                              subtitle: Text(me.studentId),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await AuthService.resetPassword(me.email);
                        if (context.mounted) showSnack(context, 'Password reset link sent to ${me.email}.');
                      },
                      icon: const Icon(Icons.lock_reset),
                      label: const Text('Change password'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        await AuthService.logout();
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Log out'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
