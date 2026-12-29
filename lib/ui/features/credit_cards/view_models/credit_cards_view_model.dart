import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/data/repositories/card_purchases_repository.dart';
import 'package:monedario/data/repositories/card_payments_repository.dart';
import 'package:monedario/data/repositories/accounts_repository.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/card_payment.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/payment_due.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/use_cases/credit_card_calendar.dart';

class CardDue extends PaymentDue {
  CardDue(this.card, this.period, DateTime date)
    : super(
        id: 'card_${card.id}_${period.year}_${period.month}',
        title: '${card.isStoreCredit ? 'Crédito' : 'Tarjeta'} · ${card.name}',
        date: date,
      );
  final CreditCard card;
  final DateTime period;
}

class CreditCardsViewModel extends ChangeNotifier {
  CreditCardsViewModel({
    required this.repository,
    required this.purchasesRepository,
    required this.paymentsRepository,
    required this.accountsRepository,
    required this.role,
    this._profileFromCache = false,
    DateTime Function()? clock,
    this.calendar = const CreditCardCalendar(),
  }) : _clock = clock ?? DateTime.now {
    retry();
    retryPurchases();
    retryPayments();
  }
  final CreditCardsRepository repository;
  final CardPurchasesRepository purchasesRepository;
  final CardPaymentsRepository paymentsRepository;
  final AccountsRepository accountsRepository;
  StreamSubscription<CardPaymentsSnapshot>? _paymentsSubscription;
  StreamSubscription<AccountsSnapshot>? _accountsSubscription;
  List<CardPayment> _payments = const [];
  List<BankAccount> _accounts = const [];
  bool _paymentsLoading = true;
  bool _accountsLoading = true;
  bool _paymentsFromCache = true;
  bool _accountsFromCache = true;
  String? _paymentsError;
  String? _accountsError;
  int _paymentGeneration = 0;
  bool get paymentsLoading => _paymentsLoading || _accountsLoading;
  String? get paymentsError => _paymentsError ?? _accountsError;
  bool get paymentsFromCache =>
      _paymentsFromCache || _accountsFromCache || fromCache;
  bool get canPay =>
      canCreatePurchase &&
      !paymentsLoading &&
      !paymentsFromCache &&
      paymentsError == null;
  List<BankAccount> get paymentAccounts =>
      List.unmodifiable(_accounts.where((a) => !a.archived));
  List<BankAccount> get allPaymentAccounts => _accounts;
  List<CardPayment> paymentsFor(String cardId) =>
      List.unmodifiable(_payments.where((p) => p.cardId == cardId));
  String newPaymentId() => paymentsRepository.newId();
  List<CardPaymentItem> itemsFor(String cardId, DateTime month) =>
      CardPaymentItem.forPeriod(_purchases, cardId, month);
  List<DateTime> periodsFor(String cardId) {
    final months = <DateTime>{};
    for (final purchase in purchasesFor(cardId)) {
      for (
        var n = purchase.previouslyPaid + 1;
        n <= purchase.installments;
        n++
      ) {
        if (!purchase.isPaid(n)) months.add(purchase.monthFor(n));
      }
    }
    return List.unmodifiable(months.toList()..sort());
  }

  List<CardDue> get pendingDues => [
    for (final card in active)
      for (final month in periodsFor(card.id))
        CardDue(card, month, calendar.dueDateForPeriod(card.settings, month)),
  ];

  void retryPayments() {
    if (_disposed) return;
    final generation = ++_paymentGeneration;
    _paymentsSubscription?.cancel();
    _accountsSubscription?.cancel();
    _paymentsLoading = true;
    _accountsLoading = true;
    _paymentsFromCache = true;
    _accountsFromCache = true;
    _paymentsError = null;
    _accountsError = null;
    _paymentsSubscription = paymentsRepository.watch().listen(
      (snapshot) {
        if (_disposed || generation != _paymentGeneration) return;
        _payments = snapshot.payments;
        _paymentsLoading = false;
        _paymentsFromCache = snapshot.fromCache;
        _paymentsError = null;
        _notify();
      },
      onError: (Object error) {
        if (_disposed || generation != _paymentGeneration) return;
        _paymentsLoading = false;
        _paymentsFromCache = true;
        _paymentsError = 'No se pudieron sincronizar los pagos.';
        _notify();
      },
    );
    _accountsSubscription = accountsRepository.watch().listen(
      (snapshot) {
        if (_disposed || generation != _paymentGeneration) return;
        _accounts = snapshot.accounts;
        _accountsLoading = false;
        _accountsFromCache = snapshot.fromCache;
        _accountsError = null;
        _notify();
      },
      onError: (Object error) {
        if (_disposed || generation != _paymentGeneration) return;
        _accountsLoading = false;
        _accountsFromCache = true;
        _accountsError = 'No se pudieron sincronizar las cuentas para el pago.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> confirmPayment(CardPayment payment) {
    if (!canPay ||
        !_cards.any((card) => card.id == payment.cardId && !card.archived) ||
        !paymentAccounts.any((account) => account.id == payment.accountId) ||
        payment.items.isEmpty ||
        payment.totalCents !=
            payment.items.fold<int>(0, (sum, item) => sum + item.amountCents) ||
        payment.date.year < 1900 ||
        payment.date.year > 2100) {
      return Future.value(
        'Revisa las cuotas, la cuenta bancaria, tu conexión y los permisos.',
      );
    }
    final card = _cards.firstWhere((card) => card.id == payment.cardId);
    return _perform(
      () => paymentsRepository.confirm(
        payment,
        purchaseIds: [
          for (final purchase in purchasesFor(payment.cardId)) purchase.id,
        ],
        expectedLastPurchaseId: card.lastPurchaseId,
      ),
    );
  }

  bool canCancelPayment(CardPayment payment) =>
      canPay &&
      !payment.cancelled &&
      _cards.any((card) => card.id == payment.cardId && !card.archived) &&
      paymentAccounts.any((account) => account.id == payment.accountId);
  Future<String?> cancelPayment(CardPayment payment) {
    if (!canCancelPayment(payment)) {
      return Future.value(
        'Necesitas conexión, permisos y un crédito y una cuenta activos para anular.',
      );
    }
    return _perform(() => paymentsRepository.cancel(payment.id));
  }

  StreamSubscription<CardPurchasesSnapshot>? _purchasesSubscription;
  List<CardPurchase> _purchases = const [];
  bool _purchasesLoading = true;
  bool _purchasesFromCache = true;
  String? _purchasesError;
  int _purchasesGeneration = 0;
  List<CardPurchase> purchasesFor(String cardId) =>
      List.unmodifiable(_purchases.where((p) => p.cardId == cardId));
  bool get purchasesLoading => _purchasesLoading;
  bool get purchasesFromCache => _purchasesFromCache;
  String? get purchasesError => _purchasesError;
  bool get canCreatePurchase =>
      canWrite &&
      !_purchasesLoading &&
      !_purchasesFromCache &&
      _purchasesError == null;
  bool canChangePurchase(CardPurchase purchase) =>
      purchase.paidInstallments.isEmpty &&
      canCreatePurchase &&
      _cards.any((card) => card.id == purchase.cardId && !card.archived) &&
      _purchases.any(
        (current) =>
            current.id == purchase.id &&
            current.cardId == purchase.cardId &&
            current.paidInstallments.isEmpty,
      );
  String newPurchaseId() => purchasesRepository.newId();

  DateTime suggestedFirstMonth(CreditCard card, DateTime date) {
    if (card.isStoreCredit) {
      final due = calendar.dueDateForPeriod(card.settings, date);
      return DateTime(date.year, date.month + (date.day >= due.day ? 1 : 0));
    }
    final due = calendar.nextCycle(card.settings, date).dueDate;
    return DateTime(due.year, due.month);
  }

  void retryPurchases() {
    if (_disposed) return;
    final generation = ++_purchasesGeneration;
    _purchasesSubscription?.cancel();
    _purchasesLoading = true;
    _purchasesFromCache = true;
    _purchasesError = null;
    _purchasesSubscription = purchasesRepository.watch().listen(
      (snapshot) {
        if (_disposed || generation != _purchasesGeneration) return;
        _purchases = snapshot.purchases;
        _purchasesLoading = false;
        _purchasesFromCache = snapshot.fromCache;
        _purchasesError = null;
        _notify();
      },
      onError: (Object error) {
        if (_disposed || generation != _purchasesGeneration) return;
        _purchasesLoading = false;
        _purchasesFromCache = true;
        _purchasesError = 'No se pudieron sincronizar las compras. Revisa tu conexión y permisos.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> createPurchase(CardPurchase purchase) {
    final error = purchase.validate();
    if (error != null) return Future.value(error);
    if (!canCreatePurchase ||
        !_cards.any((card) => card.id == purchase.cardId && !card.archived)) {
      return Future.value(
        'Necesitas un crédito activo, conexión y permisos de administrador.',
      );
    }
    return _perform(() => purchasesRepository.create(purchase));
  }

  Future<String?> updatePurchase(CardPurchase purchase) {
    final error = purchase.validate(requireActiveCategory: false);
    if (error != null) return Future.value(error);
    if (!canChangePurchase(purchase)) {
      return Future.value(
        'Necesitas una compra vigente, conexión y permisos de administrador.',
      );
    }
    return _perform(() => purchasesRepository.update(purchase));
  }

  Future<String?> deletePurchase(CardPurchase purchase) {
    if (!canChangePurchase(purchase)) {
      return Future.value(
        'Necesitas una compra vigente, conexión y permisos de administrador.',
      );
    }
    return _perform(() => purchasesRepository.delete(purchase.id));
  }

  final UserRole role;
  final CreditCardCalendar calendar;
  final DateTime Function() _clock;
  StreamSubscription<CreditCardsSnapshot>? _subscription;
  List<CreditCard> _cards = const [];
  bool _loading = true;
  bool _fromCache = true;
  bool _profileFromCache;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;
  String? _error;
  List<CreditCard> get cards => _cards;
  List<CreditCard> get active =>
      List.unmodifiable(_cards.where((card) => !card.archived));
  List<CreditCard> get archived =>
      List.unmodifiable(_cards.where((card) => card.archived));
  bool get loading => _loading;
  bool get fromCache => _fromCache || _profileFromCache;
  bool get busy => _busy;
  String? get error => _error;
  bool get canWrite =>
      role == UserRole.admin &&
      !loading &&
      !fromCache &&
      !busy &&
      error == null;
  int? get totalDebtCents => loading || (error != null && cards.isEmpty)
      ? null
      : active.fold<int>(0, (total, card) => total + card.debtCents);
  String newId() => repository.newId();
  DateTime? nextStoreDueDate(CreditCard card) {
    final month = periodsFor(card.id).firstOrNull;
    return month == null
        ? null
        : calendar.dueDateForPeriod(card.settings, month);
  }

  CreditCardCycle cycleFor(CreditCard card) =>
      calendar.nextCycle(card.settings, _clock());

  void updateProfileCache(bool fromCache) {
    if (_profileFromCache == fromCache) return;
    _profileFromCache = fromCache;
    _notify();
  }

  void retry() {
    if (_disposed) return;
    final generation = ++_generation;
    _subscription?.cancel();
    _loading = true;
    _fromCache = true;
    _error = null;
    _subscription = repository.watch().listen(
      (snapshot) {
        if (_disposed || generation != _generation) return;
        _cards = snapshot.cards;
        _fromCache = snapshot.fromCache;
        _loading = false;
        _error = null;
        _notify();
      },
      onError: (Object error) {
        if (_disposed || generation != _generation) return;
        _loading = false;
        _fromCache = true;
        _error = 'No se pudieron sincronizar los créditos. Revisa tu conexión y permisos.';
        _notify();
      },
    );
    _notify();
  }

  Future<String?> save(
    String id,
    CreditCardSettings settings, {
    required bool creating,
  }) {
    final error = settings.validate();
    if (error != null) return Future.value(error);
    return _perform(
      () => creating
          ? repository.create(id, settings)
          : repository.update(id, settings),
    );
  }

  Future<String?> archive(String id) => _perform(() => repository.archive(id));

  Future<String?> _perform(Future<void> Function() action) async {
    if (_disposed || !canWrite) {
      return 'Necesitas conexión y permisos de administrador para guardar.';
    }
    _busy = true;
    _notify();
    try {
      await action();
      return null;
    } on StateError catch (error) {
      return error.message;
    } on DataFailure catch (error) {
      return error.code == 'permission-denied'
          ? 'No tienes permiso para guardar. Revisa tu acceso y las reglas de Firestore.'
          : 'No se confirmó el guardado. Revisa tu conexión e intenta nuevamente.';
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
    _generation++;
    _subscription?.cancel();
    _purchasesGeneration++;
    _purchasesSubscription?.cancel();
    _paymentGeneration++;
    _paymentsSubscription?.cancel();
    _accountsSubscription?.cancel();
    super.dispose();
  }
}
