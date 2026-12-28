import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/models/auth_user_record.dart';
import 'package:monedario/data/repositories/auth_repository.dart';
import 'package:monedario/data/services/auth_service.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/session_user.dart';
import 'package:monedario/ui/features/auth/view_models/auth_view_model.dart';

import 'support/memory_document_store.dart';

const admin = SessionUser(
  id: 'admin',
  email: 'darteto@gmail.com',
  emailVerified: true,
  displayName: 'Dario',
  photoUrl: 'https://example.com/avatar.png',
);
const viewer = SessionUser(
  id: 'viewer',
  email: 'feergomeez28@gmail.com',
  emailVerified: true,
);

class MemoryAuthRepository implements AuthRepository {
  final users = StreamController<SessionUser?>.broadcast(sync: true);
  final profiles = <String, StreamController<SessionProfile>>{};
  Future<void> Function()? signInAction;
  int signInCalls = 0;
  int signOutCalls = 0;
  int profileWatches = 0;

  @override
  Stream<SessionUser?> watchUser() => users.stream;
  @override
  Stream<SessionProfile> watchProfile(SessionUser user) {
    profileWatches++;
    return (profiles[user.id] ??= StreamController<SessionProfile>.broadcast(
      sync: true,
    )).stream;
  }

  @override
  Future<void> signIn() async {
    signInCalls++;
    await signInAction?.call();
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    users.add(null);
  }

  Future<void> close() async {
    await users.close();
    for (final profile in profiles.values) {
      await profile.close();
    }
  }
}

class MemoryAuthService implements AuthService {
  @override
  Stream<AuthUserRecord?> get authStateChanges => Stream.value(
    const AuthUserRecord(
      id: 'admin',
      email: 'darteto@gmail.com',
      emailVerified: true,
      displayName: 'Dario',
      photoUrl: 'https://example.com/avatar.png',
    ),
  );
  @override
  Future<void> signIn() async {}
  @override
  Future<void> signOut() async {}
}

void main() {
  test('web sign-in distinguishes a closed popup from a blocked one', () async {
    final repository = MemoryAuthRepository();
    final model = AuthViewModel(repository: repository);
    addTearDown(repository.close);
    addTearDown(model.dispose);

    for (final code in ['popup-closed-by-user', 'cancelled-popup-request']) {
      repository.signInAction = () async => throw DataFailure(code);
      await model.signIn();
      expect(model.state.error, isNull);
      expect(model.state.busy, isFalse);
    }
    repository.signInAction = () async => throw const DataFailure('popup-blocked');
    await model.signIn();
    expect(model.state.error, contains('ventanas emergentes'));
  });


  test('auth repository maps identity and validates cached roles against the allowlist', () async {
    final store = MemoryDocumentStore()..fromCache = true;
    store.documents['users/admin'] = {
      'email': admin.email,
      'role': 'admin',
      'active': true,
    };
    final repository = FirebaseAuthRepository(
      auth: MemoryAuthService(),
      store: store,
    );
    final user = (await repository.watchUser().first)!;
    expect(user.displayName, 'Dario');
    expect(user.photoUrl, admin.photoUrl);
    final profile = await repository.watchProfile(user).first;
    expect(profile.role, UserRole.admin);
    expect(profile.fromCache, isTrue);
    store.documents['users/admin']!['role'] = 'viewer';
    expect((await repository.watchProfile(user).first).role, isNull);
    store.documents['users/admin']!['role'] = 'admin';
    store.documents['users/admin']!['active'] = false;
    expect((await repository.watchProfile(user).first).role, isNull);
  });

  test('unauthorized identity never subscribes to financial profile; session transitions expose immutable snapshots', () async {
    final repository = MemoryAuthRepository();
    final model = AuthViewModel(repository: repository);
    expect(model.state.status, AuthStatus.loading);
    repository.users.add(null);
    expect(model.state.status, AuthStatus.signedOut);
    repository.users.add(
      const SessionUser(
        id: 'other',
        email: 'other@example.com',
        emailVerified: true,
      ),
    );
    expect(model.state.status, AuthStatus.unauthorized);
    expect(repository.profileWatches, 0);
    repository.users.add(admin);
    repository.profiles[admin.id]!.add(
      const SessionProfile(role: UserRole.admin, fromCache: true),
    );
    final cached = model.state;
    expect(cached.status, AuthStatus.authorized);
    expect(cached.fromCache, isTrue);
    repository.profiles[admin.id]!.add(
      const SessionProfile(role: UserRole.admin, fromCache: false),
    );
    expect(model.state.fromCache, isFalse);
    expect(cached.fromCache, isTrue);
    await model.signOut();
    expect(repository.signOutCalls, 1);
    expect(model.state.status, AuthStatus.signedOut);
    expect(model.state.role, isNull);
    model.dispose();
    await repository.close();
  });

  test('switching users ignores previous authorization and retry recovers profile failures', () async {
    final repository = MemoryAuthRepository();
    final model = AuthViewModel(repository: repository);
    repository.users.add(admin);
    repository.profiles[admin.id]!.add(
      const SessionProfile(role: UserRole.admin, fromCache: false),
    );
    repository.users.add(viewer);
    repository.profiles[admin.id]!.add(
      const SessionProfile(role: UserRole.admin, fromCache: false),
    );
    expect(model.state.status, AuthStatus.loading);
    expect(model.state.role, isNull);
    repository.profiles[viewer.id]!.addError(const DataFailure('unavailable'));
    expect(model.state.status, AuthStatus.failed);
    model.retry();
    repository.profiles[viewer.id]!.add(
      const SessionProfile(role: null, fromCache: true),
    );
    expect(model.state.status, AuthStatus.pending);
    repository.profiles[viewer.id]!.add(
      const SessionProfile(role: UserRole.viewer, fromCache: false),
    );
    expect(model.state.status, AuthStatus.authorized);
    expect(model.state.role, UserRole.viewer);
    model.dispose();
    await repository.close();
  });

  test('sign-in guards duplicate commands, treats cancellation silently and reports network errors', () async {
    final repository = MemoryAuthRepository();
    final completion = Completer<void>();
    repository.signInAction = () => completion.future;
    final model = AuthViewModel(repository: repository);
    final operation = model.signIn();
    await model.signIn();
    expect(repository.signInCalls, 1);
    expect(model.state.busy, isTrue);
    completion.completeError(const DataFailure('canceled'));
    await operation;
    expect(model.state.busy, isFalse);
    expect(model.state.error, isNull);
    repository.signInAction = () async =>
        throw const DataFailure('network-request-failed');
    await model.signIn();
    expect(model.state.error, contains('No hay conexión'));
    model.dispose();
    await repository.close();
  });

  test('auth stream failure removes previous authorization and retry starts a new subscription', () async {
    final repository = MemoryAuthRepository();
    final model = AuthViewModel(repository: repository);
    repository.users.add(admin);
    repository.profiles[admin.id]!.add(
      const SessionProfile(role: UserRole.admin, fromCache: false),
    );
    repository.users.addError(const DataFailure('unavailable'));
    expect(model.state.role, isNull);
    expect(model.state.status, AuthStatus.failed);
    model.retry();
    repository.users.add(null);
    expect(model.state.status, AuthStatus.signedOut);
    model.dispose();
    await repository.close();
  });
}
