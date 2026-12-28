import '../../domain/models/access_policy.dart';
import '../../domain/models/session_user.dart';
import '../services/auth_service.dart';
import '../services/document_store.dart';

abstract interface class AuthRepository {
  Stream<SessionUser?> watchUser();
  Stream<SessionProfile> watchProfile(SessionUser user);
  Future<void> signIn();
  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  const FirebaseAuthRepository({required this._auth, required this._store});
  final AuthService _auth;
  final DocumentStore _store;

  @override
  Stream<SessionUser?> watchUser() => _auth.authStateChanges.map(
    (user) => user == null
        ? null
        : SessionUser(
            id: user.id,
            email: user.email,
            emailVerified: user.emailVerified,
            displayName: user.displayName,
            photoUrl: user.photoUrl,
          ),
  );

  @override
  Stream<SessionProfile> watchProfile(SessionUser user) => _store
      .watchDocument('users/${user.id}')
      .map(
        (snapshot) => SessionProfile(
          role: AccessPolicy.roleFor(
            email: user.email,
            emailVerified: user.emailVerified,
            profile: snapshot.document.data(),
          ),
          fromCache: snapshot.fromCache,
        ),
      );

  @override
  Future<void> signIn() => _auth.signIn();
  @override
  Future<void> signOut() => _auth.signOut();
}
