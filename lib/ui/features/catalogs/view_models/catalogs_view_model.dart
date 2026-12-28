import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/data/repositories/catalogs_repository.dart';

class CatalogsViewModel extends ChangeNotifier {
  CatalogsViewModel({required this.repository, required this.role}) {
    retry();
  }
  final CatalogsRepository repository;
  final UserRole role;
  List<Bank> _banks = Bank.values;
  List<MovementCategory> _categories = MovementCategory.values;
  bool _fromCache = true;
  bool _busy = false;
  String? _error;
  List<Bank> get banks => _banks;
  List<MovementCategory> get categories => _categories;
  bool get fromCache => _fromCache;
  bool get busy => _busy;
  String? get error => _error;
  bool _initialized = false;
  bool _disposed = false;
  StreamSubscription<CatalogsSnapshot>? _subscription;
  bool get canWrite =>
      role == UserRole.admin && !fromCache && !busy && error == null;
  String newId() => repository.newId();
  Bank? bank(Bank? fallback) =>
      banks.where((b) => b.id == fallback?.id).firstOrNull ?? fallback;
  MovementCategory category(MovementCategory fallback) =>
      categories.where((c) => c.name == fallback.name).firstOrNull ?? fallback;

  void retry() {
    _subscription?.cancel();
    _initialized = false;
    _error = null;
    _fromCache = true;
    _subscription = repository.watch().listen(
      (snapshot) {
        _banks = snapshot.banks;
        _categories = snapshot.categories;
        _fromCache = snapshot.fromCache;
        _error = null;
        _notify();
        if (!fromCache && role == UserRole.admin && !_initialized) {
          _initialized = true;
          unawaited(_save(repository.initialize));
        }
      },
      onError: (Object failure) {
        _fromCache = true;
        _error = 'No se pudieron sincronizar los catálogos. Revisa tu conexión y las reglas de Firestore.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> saveBank(Bank bank) => _save(() => repository.saveBank(bank));
  Future<String?> saveCategory(MovementCategory category) =>
      _save(() => repository.saveCategory(category));
  Future<String?> _save(Future<void> Function() action) async {
    if (!canWrite) return 'Necesitas conexión y permisos de administrador.';
    _busy = true;
    _notify();
    try {
      await action();
      _error = null;
      return null;
    } catch (_) {
      _error = 'No se confirmó el guardado del catálogo. Revisa tu conexión y las reglas de Firestore.';
      return error;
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
