import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models.dart';

/// Firebase Authentication + the user's profile record in Realtime Database.
class AuthService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseDatabase.instance;

  static Stream<User?> authChanges() => _auth.authStateChanges();
  static User? get currentUser => _auth.currentUser;

  static Stream<AppUser?> profile(String uid) => _db.ref('users/$uid').onValue.map((e) {
        final v = e.snapshot.value;
        return v == null ? null : AppUser.fromMap(uid, asMap(v));
      });

  static Future<void> login(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    await FirebaseAnalytics.instance.logLogin(loginMethod: 'email');
  }

  static Future<void> register({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    String studentId = '',
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    final uid = cred.user!.uid;
    await cred.user!.updateDisplayName(name.trim());
    await _db.ref('users/$uid').set({
      'name': name.trim(),
      'email': email.trim(),
      'role': role.name,
      'studentId': role == UserRole.student ? studentId.trim() : '',
      'createdAt': ServerValue.timestamp,
    });
    await FirebaseAnalytics.instance.logSignUp(signUpMethod: 'email', parameters: {'role': role.name});
  }

  static Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  static Future<void> logout() => _auth.signOut();

  static Future<void> updateProfile(String uid, Map<String, Object?> values) =>
      _db.ref('users/$uid').update(values);

  /// Readable messages for the common Firebase Auth errors.
  static String message(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'That email address is not valid.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Wrong email or password.';
        case 'email-already-in-use':
          return 'An account already exists for that email.';
        case 'weak-password':
          return 'Password must be at least 6 characters.';
        case 'too-many-requests':
          return 'Too many attempts. Try again later.';
        case 'network-request-failed':
          return 'No internet connection.';
      }
      return error.message ?? error.code;
    }
    return error.toString();
  }
}
