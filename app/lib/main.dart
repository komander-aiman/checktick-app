import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'models.dart';
import 'screens/auth/login_screen.dart';
import 'screens/lecturer/lecturer_home.dart';
import 'screens/student/student_home.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? setupError;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }
    await NotificationService.init();
  } catch (e) {
    setupError = e;
  }
  ApiService.wakeUp(); // start waking the Render server while the user logs in
  runApp(CheckTickApp(setupError: setupError));
}

class CheckTickApp extends StatelessWidget {
  final Object? setupError;
  const CheckTickApp({super.key, this.setupError});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0E9F6E));
    return MaterialApp(
      title: 'Check&Tick',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
      ),
      home: setupError == null ? const AuthGate() : SetupErrorScreen(error: setupError!),
    );
  }
}

/// Logged out -> login. Logged in -> lecturer or student home by role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.authChanges(),
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) return const LoadingScreen();
        final user = authSnap.data;
        if (user == null) {
          NotificationService.stop();
          return const LoginScreen();
        }
        return StreamBuilder<AppUser?>(
          stream: AuthService.profile(user.uid),
          builder: (context, profileSnap) {
            if (!profileSnap.hasData) {
              // Right after registering, the profile record may still be on its way.
              if (profileSnap.connectionState == ConnectionState.active && profileSnap.data == null) {
                return const LoadingScreen(message: 'Setting up your account…');
              }
              return const LoadingScreen();
            }
            final me = profileSnap.data!;
            return me.isLecturer ? LecturerHome(me: me) : StudentHome(me: me);
          },
        );
      },
    );
  }
}

class SetupErrorScreen extends StatelessWidget {
  final Object error;
  const SetupErrorScreen({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off, size: 64),
              const SizedBox(height: 16),
              Text('Firebase is not configured', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text('Run "flutterfire configure" in the app folder, then restart the app.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Text('$error', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
