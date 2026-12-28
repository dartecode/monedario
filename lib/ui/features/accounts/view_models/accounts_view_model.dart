import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/data/repositories/accounts_repository.dart';
import 'package:monedario/domain/models/bank.dart';

class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel({required this.repository, required this.role}) {
    retry();
  }

  final AccountsRepository repository;
  final UserRole role;
  StreamSubscription<AccountsSnapshot>? _subscription;
  List<BankAccount> _accounts = const [];
  bool _loading = true;
  bool _fromCache = true;
  bool _busy = false;
  String? _error;
  DateTime? _lastServerUpdate;
  List<BankAccount> get accounts => _accounts;
  bool get loading => _loading;
  bool get fromCache => _fromCache;
  bool get busy => _busy;
  String? get error => _error;
  DateTime? get lastServerUpdate => _lastServerUpdate;
  bool _disposed = false;

  bool get canWrite =>
      role == UserRole.admin &&
      !loading &&
      !fromCache &&
      !busy &&
      error == null;
  List<BankAccount> get active =>
      List.unmodifiable(accounts.where((a) => !a.archived));
  List<BankAccount> get archived =>
      List.unmodifiable(accounts.where((a) => a.archived));
  int get totalCents => active.fold(0, (total, a) => total + a.balanceCents);
  String newId() => repository.newId();

  void retry() {
    _subscription?.cancel();
    _loading = true;
    _error = null;
    _subscription = repository.watch().listen(
      (snapshot) {
        _accounts = snapshot.accounts;
        _fromCache = snapshot.fromCache;
        _loading = false;
        _error = null;
        if (!fromCache) _lastServerUpdate = DateTime.now();
        _notify();
      },
      onError: (Object failure) {
        _loading = false;
        _fromCache = true;
        _error = 'No se pudieron sincronizar las cuentas. Revisa tu conexión y permisos.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> create(
    String id,
    String name,
    int cents, {
    required Bank bank,
  }) => _save(() => repository.create(id, name, cents, bank: bank));
  Future<String?> rename(String id, String name, {Bank? bank}) =>
      _save(() => repository.rename(id, name, bank: bank));
  Future<String?> archive(String id) => _save(() => repository.archive(id));

  Future<String?> _save(Future<void> Function() action) async {
    if (!canWrite) {
      return 'Necesitas permisos de administrador y conexión para guardar.';
    }
    _busy = true;
    _notify();
    try {
      await action();
      return null;
    } on DataFailure catch (failure) {
      return failure.code == 'permission-denied'
          ? 'No tienes permiso para guardar. Verifica tu acceso y las reglas de Firestore.'
          : 'No se confirmó el guardado. Revisa tu conexión e intenta nuevamente.';
    } on StateError catch (failure) {
      return failure.message;
    } catch (_) {
      return 'No se confirmó el guardado. Intenta nuevamente.';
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
