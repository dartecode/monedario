import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/transfer.dart';
import 'package:monedario/data/repositories/transfers_repository.dart';

class TransfersViewModel extends ChangeNotifier {
  TransfersViewModel({required this.repository, required this.role}) {
    retry();
  }
  final TransfersRepository repository;
  final UserRole role;
  StreamSubscription<TransfersSnapshot>? _subscription;
  List<BankTransfer> _transfers = const [];
  bool _loading = true;
  bool _fromCache = true;
  bool _busy = false;
  String? _error;
  List<BankTransfer> get transfers => _transfers;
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
        _transfers = snapshot.transfers;
        _loading = false;
        _fromCache = snapshot.fromCache;
        _error = null;
        _notify();
      },
      onError: (Object failure) {
        _loading = false;
        _fromCache = true;
        _error = 'No se pudieron sincronizar las transferencias. Revisa tu conexión y permisos.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> save(BankTransfer transfer, {required bool creating}) async {
    final error = transfer.validate();
    if (error != null) return error;
    return _perform(() => repository.save(transfer, creating: creating));
  }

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
          : 'No se confirmó la transferencia. Revisa tu conexión e intenta nuevamente.';
    } catch (_) {
      return 'No se confirmó la transferencia. Intenta nuevamente.';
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
