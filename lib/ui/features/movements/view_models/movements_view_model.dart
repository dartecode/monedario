import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/data/repositories/movements_repository.dart';

class MovementsViewModel extends ChangeNotifier {
  MovementsViewModel({required this.repository, required this.role}) {
    retry();
  }

  final MovementsRepository repository;
  final UserRole role;
  StreamSubscription<MovementsSnapshot>? _subscription;
  List<Movement> _movements = const [];
  bool _loading = true;
  bool _fromCache = true;
  bool _busy = false;
  String? _error;
  List<Movement> get movements => _movements;
  bool get loading => _loading;
  bool get fromCache => _fromCache;
  bool get busy => _busy;
  String? get error => _error;
  bool _disposed = false;

  bool get canWrite =>
      role == UserRole.admin &&
      !loading &&
      !fromCache &&
      !busy &&
      error == null;
  String newId() => repository.newId();

  void retry() {
    _subscription?.cancel();
    _loading = true;
    _error = null;
    _subscription = repository.watch().listen(
      (snapshot) {
        _movements = snapshot.movements;
        _loading = false;
        _fromCache = snapshot.fromCache;
        _error = null;
        _notify();
      },
      onError: (Object failure) {
        _loading = false;
        _fromCache = true;
        _error = 'No se pudo sincronizar el historial. Revisa tu conexión y permisos.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> save(Movement movement, {required bool creating}) =>
      _perform(() => repository.save(movement, creating: creating));
  Future<String?> delete(String id) => _perform(() => repository.delete(id));

  Future<String?> _perform(Future<void> Function() action) async {
    if (!canWrite) {
      return 'Necesitas permisos de administrador y conexión para guardar.';
    }
    _busy = true;
    _notify();
    try {
      await action();
      return null;
    } on StateError catch (failure) {
      return failure.message;
    } on DataFailure catch (failure) {
      return failure.code == 'permission-denied'
          ? 'No tienes permiso para guardar. Revisa tu acceso y las reglas de Firestore.'
          : 'No se confirmó la operación. Revisa tu conexión e intenta nuevamente.';
    } catch (_) {
      return 'No se confirmó la operación. Intenta nuevamente.';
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
    _subscription?.cancel();
    super.dispose();
  }
}
