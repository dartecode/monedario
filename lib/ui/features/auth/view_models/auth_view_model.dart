import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:monedario/data/repositories/auth_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/session_user.dart';

enum AuthStatus {
  loading,
  signedOut,
  unauthorized,
  pending,
  authorized,
  failed,
}

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.role,
    this.fromCache = true,
    this.busy = false,
    this.error,
  });
  final AuthStatus status;
  final SessionUser? user;
  final UserRole? role;
  final bool fromCache;
  final bool busy;
  final String? error;
}

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({required this._repository}) {
    _watchUser();
  }

  void _watchUser() {
    _authSubscription = _repository.watchUser().listen(
      _onUser,
      onError: (Object error) {
        _generation++;
        _profileSubscription?.cancel();
        _user = null;
        _role = null;
        _status = AuthStatus.failed;
        _error = 'No se pudo recuperar la sesión.';
        _notify();
      },
    );
  }

  final AuthRepository _repository;
  StreamSubscription<SessionUser?>? _authSubscription;
  StreamSubscription<SessionProfile>? _profileSubscription;
  SessionUser? _user;
  UserRole? _role;
  AuthStatus _status = AuthStatus.loading;
  bool _fromCache = true;
  bool _busy = false;
  String? _error;
  bool _disposed = false;
  int _generation = 0;

  AuthState get state => AuthState(
    status: _status,
    user: _user,
    role: _role,
    fromCache: _fromCache,
    busy: _busy,
    error: _error,
  );

  void _onUser(SessionUser? user) {
    if (_disposed) return;
    _generation++;
    _profileSubscription?.cancel();
    _user = user;
    _role = null;
    _fromCache = true;
    _error = null;
    if (user == null) {
      _status = AuthStatus.signedOut;
    } else if (!user.isAllowed) {
      _status = AuthStatus.unauthorized;
    } else {
      _watchProfile(user);
      return;
    }
    _notify();
  }

  void retryProfile() {
    final user = _user;
    if (user == null || !user.isAllowed) return;
    _generation++;
    _profileSubscription?.cancel();
    _watchProfile(user);
  }

  void retry() {
    if (_user != null) {
      retryProfile();
    } else {
      _authSubscription?.cancel();
      _status = AuthStatus.loading;
      _error = null;
      _watchUser();
      _notify();
    }
  }

  void _watchProfile(SessionUser user) {
    final generation = _generation;
    _status = AuthStatus.loading;
    _error = null;
    _profileSubscription = _repository
        .watchProfile(user)
        .listen(
          (profile) {
            if (_disposed || generation != _generation) return;
            _role = profile.role;
            _fromCache = profile.fromCache;
            _status = profile.role == null
                ? AuthStatus.pending
                : AuthStatus.authorized;
            _error = null;
            _notify();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            _role = null;
            _status = AuthStatus.failed;
            _error = 'No se pudo verificar tu autorización. Revisa la conexión y las reglas de Firestore.';
            _notify();
          },
        );
    _notify();
  }

  Future<void> signIn() => _perform(_repository.signIn);
  Future<void> signOut() => _perform(_repository.signOut);

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy || _disposed) return;
    _busy = true;
    _error = null;
    _notify();
    try {
      await action();
    } on DataFailure catch (error) {
      _error = switch (error.code) {
        'canceled' || 'popup-closed-by-user' || 'cancelled-popup-request' => null,
        'popup-blocked' =>
          'Permite las ventanas emergentes para ingresar con Google.',
        'unauthorized-domain' =>
          'Este dominio no está autorizado en Firebase Authentication.',
        'network-request-failed' =>
          'No hay conexión. Intenta nuevamente cuando tengas internet.',
        'google-sign-in-failed' => 'No se pudo ingresar con Google. Revisa tu conexión y la configuración de la aplicación.',
        _ => 'No se pudo completar el acceso. Intenta nuevamente.',
      };
    } catch (_) {
      _error = 'No se pudo completar la operación. Reintenta.';
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _authSubscription?.cancel();
    _profileSubscription?.cancel();
    super.dispose();
  }
}
