import 'dart:async';

import 'package:flutter/material.dart';
import 'package:monedario/data/repositories/recurring_repository.dart';
import 'package:monedario/data/services/expense_reminders.dart';
import 'package:monedario/domain/models/payment_due.dart';
import 'package:monedario/domain/models/recurring_expense.dart';

import '../../credit_cards/view_models/credit_cards_view_model.dart';
import '../../movements/view_models/movements_view_model.dart';

class RecurringViewModel extends ChangeNotifier {
  RecurringViewModel(
    this.repository,
    this.movements,
    this.cards,
    this.canRegister,
  ) {
    movements.addListener(refresh);
    cards.addListener(refresh);
    retry();
    _lifecycle = AppLifecycleListener(onResume: refresh);
    _scheduleDay();
  }
  final RecurringRepository repository;
  final MovementsViewModel movements;
  final CreditCardsViewModel cards;
  final bool Function() canRegister;
  final _alerts = ExpenseReminders();
  late final AppLifecycleListener _lifecycle;
  late Timer _timer;
  StreamSubscription? _subscription;
  bool _disposed = false;
  bool _busy = false;
  bool cached = true;
  bool loading = true;
  String? error;
  String? reminderError;
  List<RecurringExpense> items = const [];
  List<ExpenseDue> pending = const [];
  DateTime today = DateUtils.dateOnly(DateTime.now());
  bool get canWrite =>
      !cached && !loading && !_busy && error == null && canRegister();
  bool get supportsReminders => ExpenseReminders.supported;

  void _scheduleDay() {
    final now = DateTime.now();
    _timer = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        refresh();
        _scheduleDay();
      },
    );
  }

  void retry() {
    _subscription?.cancel();
    loading = true;
    error = null;
    _subscription = repository.watch().listen(
      (snapshot) {
        items = snapshot.items;
        cached = snapshot.cached;
        error = null;
        loading = false;
        refresh();
      },
      onError: (Object failure) {
        loading = false;
        error = 'No se pudieron sincronizar los gastos recurrentes.';
        if (!_disposed) notifyListeners();
      },
    );
    notifyListeners();
  }

  Iterable<ExpenseDue> pendingThrough(DateTime end) sync* {
    final paid = movements.movements.map((m) => m.id).toSet();
    for (final item in items) {
      yield* item.pending(paid, end).takeWhile((due) => !due.date.isAfter(end));
    }
  }

  bool isPending(ExpenseDue due) =>
      pendingThrough(due.date).any((d) => d.id == due.id);

  void refresh() {
    if (_disposed) return;
    today = DateUtils.dateOnly(DateTime.now());
    final paid = movements.movements.map((m) => m.id).toSet();
    pending = [for (final item in items) ...item.pending(paid, today)]
      ..sort((a, b) => a.date.compareTo(b.date));
    if (!cached &&
        !loading &&
        error == null &&
        !movements.loading &&
        !movements.fromCache &&
        movements.error == null &&
        !cards.loading &&
        !cards.fromCache &&
        cards.error == null &&
        !cards.purchasesLoading &&
        !cards.purchasesFromCache &&
        cards.purchasesError == null &&
        supportsReminders) {
      unawaited(
        _sync([
          for (final item in items) ...item.pending(paid, today, upcoming: 22),
          ...cards.pendingDues,
        ]),
      );
    }
    notifyListeners();
  }

  Future<void> _sync(Iterable<PaymentDue> dues) async {
    try {
      await _alerts.replace(dues);
      reminderError = null;
    } catch (_) {
      reminderError = 'No se pudieron actualizar los avisos del dispositivo.';
    }
    if (!_disposed) notifyListeners();
  }

  Future<String> enable() async {
    try {
      if (await _alerts.enable()) {
        refresh();
        return 'Avisos permitidos en este dispositivo.';
      }
    } catch (_) {
      return 'No se pudieron activar los avisos.';
    }
    return 'Permite las notificaciones en los ajustes del dispositivo.';
  }

  Future<String?> create(RecurringExpense item) =>
      _save(() => repository.create(item));
  Future<String?> change(RecurringExpense item, SeriesStatus status) =>
      _save(() => repository.change(item, status));
  Future<String?> _save(Future<void> Function() action) async {
    if (!canWrite) return 'Necesitas conexión y permisos de administrador.';
    _busy = true;
    notifyListeners();
    try {
      await action();
      return null;
    } on StateError catch (e) {
      return e.message;
    } catch (_) {
      return 'No se confirmó el cambio. Revisa la conexión y tus permisos.';
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    movements.removeListener(refresh);
    cards.removeListener(refresh);
    _timer.cancel();
    _lifecycle.dispose();
    unawaited(_sync([]));
    super.dispose();
  }
}
