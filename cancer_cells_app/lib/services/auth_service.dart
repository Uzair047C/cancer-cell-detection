import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/app_config.dart';
import '../firebase_options.dart';

/// Auth error whose message is safe to show to the user.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Wraps Firebase Auth (Google OAuth + email/password).
///
/// If Firebase credentials have not been added yet (or the app runs on a
/// platform without Firebase Auth support), the service exposes an offline
/// mode so the rest of the app remains usable.
class AuthService extends ChangeNotifier {
  FirebaseAuth? _auth;
  StreamSubscription<User?>? _authSubscription;
  User? _user;
  bool _initializing = true;
  bool _firebaseAvailable = false;
  bool _offline = false;
  bool _googleInitialized = false;
  String? _setupMessage;

  bool get initializing => _initializing;
  bool get firebaseAvailable => _firebaseAvailable;
  bool get isOffline => _offline;
  bool get isSignedIn => _user != null || _offline;
  User? get user => _user;
  String? get setupMessage => _setupMessage;

  /// Firebase UID, or `local` when running in offline mode.
  String get ownerId => _user?.uid ?? 'local';

  String get displayName {
    final current = _user;
    if (current == null) return 'Offline user';
    final name = current.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = current.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'User';
  }

  String get email => _user?.email ?? '';
  String? get photoUrl => _user?.photoURL;

  String get providerLabel {
    if (_offline) return 'Offline mode';
    final ids =
        _user?.providerData.map((p) => p.providerId).toList() ?? const [];
    if (ids.contains('google.com')) return 'Google';
    if (ids.contains('password')) return 'Email';
    return 'Signed in';
  }

  Future<void> init() async {
    _initializing = true;

    if (!AppConfig.isFirebaseConfigured) {
      _firebaseAvailable = false;
      _setupMessage =
          'Firebase is not configured yet. Add your Firebase options and '
          'Google OAuth client IDs in lib/config/app_config.dart, then '
          'rebuild the app.';
      _initializing = false;
      notifyListeners();
      return;
    }

    if (!AppConfig.supportsFirebaseAuth) {
      _firebaseAvailable = false;
      _setupMessage =
          'Firebase Auth is not available on this platform. The app runs in '
          'offline mode and reports stay on this device.';
      _initializing = false;
      notifyListeners();
      return;
    }

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final auth = FirebaseAuth.instance;
      _auth = auth;
      _user = auth.currentUser;
      _authSubscription = auth.authStateChanges().listen((user) {
        _user = user;
        if (user != null) _offline = false;
        notifyListeners();
      });
      _firebaseAvailable = true;
      _setupMessage = null;
    } catch (e) {
      _firebaseAvailable = false;
      _setupMessage = 'Firebase failed to initialise: $e';
    }

    _initializing = false;
    notifyListeners();
  }

  FirebaseAuth _requireFirebase() {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        'Firebase Auth is not available. Configure Firebase and restart the app.',
      );
    }
    return auth;
  }

  Future<void> _ensureGoogleInitialized() async {
    if (_googleInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: AppConfig.googleServerClientId,
      clientId: defaultTargetPlatform == TargetPlatform.iOS
          ? AppConfig.googleIosClientId
          : null,
    );
    _googleInitialized = true;
  }

  /// Opens the Google account picker and exchanges the ID token for a
  /// Firebase session.
  Future<void> signInWithGoogle() async {
    final auth = _requireFirebase();
    if (!AppConfig.isGoogleOAuthConfigured) {
      throw const AuthException(
        'Google OAuth client ID is not configured yet. Add it in '
        'lib/config/app_config.dart (see README).',
      );
    }
    try {
      await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthException(
          'Google Sign-In did not return an ID token. Check the Web client ID '
          '(serverClientId) and the SHA-1 fingerprint registered in Firebase.',
        );
      }
      await auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      throw AuthException(
        'Google Sign-In failed: ${e.description ?? e.code.name}',
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException('Google Sign-In failed: $e');
    }
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final auth = _requireFirebase();
    try {
      await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    }
  }

  Future<void> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final auth = _requireFirebase();
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final trimmedName = name.trim();
      if (trimmedName.isNotEmpty) {
        await credential.user?.updateDisplayName(trimmedName);
        await credential.user?.reload();
        _user = auth.currentUser;
        notifyListeners();
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final auth = _requireFirebase();
    try {
      await auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    }
  }

  /// Allows using the app without an account when Firebase is not available
  /// (unconfigured placeholders or unsupported desktop platform).
  void continueOffline() {
    if (_firebaseAvailable) return;
    _offline = true;
    notifyListeners();
  }

  Future<void> signOut() async {
    if (_offline) {
      _offline = false;
      notifyListeners();
      return;
    }
    if (_googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Best effort — the Firebase sign-out below is what matters.
      }
    }
    try {
      await _auth?.signOut();
    } catch (_) {
      // Ignore — local state is cleared below.
    }
    _user = null;
    notifyListeners();
  }

  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists with this email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled in Firebase Console '
            '(Authentication → Sign-in method).';
      case 'account-exists-with-different-credential':
        return 'An account already exists with this email using a different '
            'sign-in method.';
      case 'missing-email':
        return 'Please enter your email address.';
      default:
        return e.message ?? 'Authentication failed (${e.code}).';
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
