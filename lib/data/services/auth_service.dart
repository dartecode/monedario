import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../firebase_options.dart';
import '../../domain/models/data_failure.dart';
import '../models/auth_user_record.dart';

abstract interface class AuthService {
  Stream<AuthUserRecord?> get authStateChanges;
  Future<void> signIn();
  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService({required this._auth, required this._google});
  final FirebaseAuth _auth;
  final GoogleSignIn _google;
  Future<void>? _initialization;

  @override
  Stream<AuthUserRecord?> get authStateChanges => _auth.authStateChanges().map(
    (user) => user == null
        ? null
        : AuthUserRecord(
            id: user.uid,
            email: user.email,
            emailVerified: user.emailVerified,
            displayName: user.displayName,
            photoUrl: user.photoURL,
          ),
  );

  @override
  Future<void> signIn() async {
    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..setCustomParameters({'prompt': 'select_account'});
        await _auth.signInWithPopup(provider);
        return;
      }
      await (_initialization ??= _initializeGoogle());
      final account = await _google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) {
        throw FirebaseAuthException(code: 'missing-google-token');
      }
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: token),
      );
    } on GoogleSignInException catch (error) {
      throw DataFailure(
        error.code == GoogleSignInExceptionCode.canceled
            ? 'canceled'
            : 'google-sign-in-failed',
      );
    } on FirebaseAuthException catch (error) {
      throw DataFailure(error.code);
    }
  }

  Future<void> _initializeGoogle() async {
    try {
      await _google.initialize(
        clientId: DefaultFirebaseOptions.currentPlatform.iosClientId,
      );
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      // End Firebase access even if Google's local session cleanup fails.
      await _auth.signOut();
      if (_initialization != null) await _google.signOut();
    } on FirebaseAuthException catch (error) {
      throw DataFailure(error.code);
    } on GoogleSignInException catch (_) {
      throw const DataFailure('google-sign-out-failed');
    }
  }
}
