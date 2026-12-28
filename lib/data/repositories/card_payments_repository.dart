import 'dart:convert';

import '../../domain/models/account.dart';
import '../../domain/models/card_payment.dart';
import '../../domain/models/card_purchase.dart';
import '../models/card_payment_record.dart';
import '../services/document_store.dart';
import 'card_purchases_repository.dart';
import 'credit_cards_repository.dart';

abstract interface class CardPaymentsRepository {
  String newId();
  Stream<CardPaymentsSnapshot> watch();
  Future<void> confirm(
    CardPayment payment, {
    required List<String> purchaseIds,
    String? expectedLastPurchaseId,
  });
  Future<void> cancel(String id);
}

class FirebaseCardPaymentsRepository implements CardPaymentsRepository {
  const FirebaseCardPaymentsRepository(this._store);
  final DocumentStore _store;
  static const collection = 'households/shared/cardPayments';
  static final _idPattern = RegExp(r'^[a-zA-Z0-9_-]{1,150}$');
  static final _monthPattern = RegExp(r'^\d{4}-\d{2}$');
  static final _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  @override
  String newId() => _store.newId(collection);

  @override
  Stream<CardPaymentsSnapshot> watch() => _store
      .watch(collection)
      .map(
        (snapshot) => CardPaymentsSnapshot(
          fromCache: snapshot.fromCache,
          payments: snapshot.docs.map(CardPaymentRecord.decode).toList()
            ..sort((a, b) => b.date.compareTo(a.date)),
        ),
      );

  static String _validId(String value, String message) {
    if (!_idPattern.hasMatch(value)) throw StateError(message);
    return value;
  }

  static DateTime _parseDay(String value) {
    if (!_dayPattern.hasMatch(value)) throw StateError('Fecha inválida.');
    final date = DateTime.tryParse(value);
    if (date == null ||
        paymentDateKey(DateTime(date.year, date.month, date.day)) != value ||
        date.year < 1900 ||
        date.year > 2100) {
      throw StateError('Fecha fuera del intervalo permitido.');
    }
    return date;
  }

  static String _parseMonth(String value) {
    if (!_monthPattern.hasMatch(value)) throw StateError('Fecha inválida.');
    final date = DateTime.tryParse('$value-01');
    if (date == null ||
        paymentMonthKey(DateTime(date.year, date.month)) != value ||
        date.year < 1900 ||
        date.year > 2100) {
      throw StateError('Fecha fuera del intervalo permitido.');
    }
    return value;
  }

  static List<Map<String, dynamic>> _canonical(List<CardPaymentItem> items) {
    final sorted = [...items]
      ..sort((a, b) => a.purchaseId.compareTo(b.purchaseId));
    return [
      for (final item in sorted)
        {
          'purchaseId': item.purchaseId,
          'number': item.number,
          'amountCents': item.amountCents,
          'category': item.category.name,
          'description': item.description,
        },
    ];
  }

  static Map<String, dynamic> _itemsByPurchase(List<CardPaymentItem> items) {
    final sorted = [...items]
      ..sort((a, b) => a.purchaseId.compareTo(b.purchaseId));
    return {for (final item in sorted) item.purchaseId: _itemFields(item)};
  }

  static String _fingerprint(
    String cardId,
    String accountId,
    String date,
    String period,
    List<CardPaymentItem> items,
  ) => jsonEncode([cardId, accountId, date, period, _canonical(items)]);

  static Map<String, dynamic> _itemFields(CardPaymentItem item) => {
    'number': item.number,
    'amountCents': item.amountCents,
    'category': item.category.name,
    'description': item.description,
  };

  static void _validateItems(List<CardPaymentItem> items) {
    if (items.isEmpty || items.length > 10) {
      throw StateError(
        'Revisa las cuotas del período (entre 1 y 10 compras).',
      );
    }
    final identifier = _idPattern;
    for (final item in items) {
      if (!identifier.hasMatch(item.purchaseId) ||
          item.number < 1 ||
          item.amountCents <= 0 ||
          item.amountCents > Usd.maxCents) {
        throw StateError('Las cuotas del pago no son válidas.');
      }
    }
  }

  @override
  Future<void> confirm(
    CardPayment payment, {
    required List<String> purchaseIds,
    String? expectedLastPurchaseId,
  }) async {
    final cardId = _validId(
      payment.cardId,
      'Identificador de tarjeta inválido.',
    );
    final accountId = _validId(
      payment.accountId,
      'Identificador de cuenta inválido.',
    );
    final paymentId = _validId(payment.id, 'Identificador de pago inválido.');
    _parseDay(paymentDateKey(payment.date));
    _parseMonth(payment.period);
    _validateItems(payment.items);
    final totalCents = payment.items.fold<int>(
      0,
      (sum, item) => sum + item.amountCents,
    );
    if (totalCents != payment.totalCents) {
      throw StateError('Los importes del pago no coinciden con el total.');
    }
    final dateKey = paymentDateKey(payment.date);
    final fingerprint = _fingerprint(
      cardId,
      accountId,
      dateKey,
      payment.period,
      payment.items,
    );

    final path = '$collection/$paymentId';
    final cardPath = '${FirestoreCreditCardsRepository.collection}/$cardId';
    final accountPath = 'households/shared/accounts/$accountId';

    await _store.runTransaction((transaction) async {
      final existing = await transaction.get(path);
      if (existing.exists) {
        final data = existing.data()!;
        if (data['fingerprint'] == fingerprint &&
            data['status'] == 'confirmed') {
          return;
        }
        throw StateError(
          'El pago ya existe con otros datos o fue anulado. Actualiza la lista.',
        );
      }
      final card = (await transaction.get(cardPath)).data();
      if (card == null || card['archived'] != false) {
        throw StateError('La tarjeta no existe o está archivada.');
      }
      if (card['lastPurchaseId'] != expectedLastPurchaseId) {
        throw StateError(
          'Las cuotas cambiaron. Revisa nuevamente el período antes de pagar.',
        );
      }
      final account = (await transaction.get(accountPath)).data();
      if (account == null || account['archived'] != false) {
        throw StateError('La cuenta bancaria no existe o está archivada.');
      }
      if (card['currency'] != 'USD' || account['currency'] != 'USD') {
        throw StateError(
          'Revisa los saldos y la moneda de la tarjeta y cuenta.',
        );
      }
      final debtCents = card['debtCents'];
      final pendingInstallments = card['pendingInstallments'];
      final balanceCents = account['balanceCents'];
      if (debtCents is! int ||
          pendingInstallments is! int ||
          balanceCents is! int) {
        throw StateError(
          'Revisa los saldos y la moneda de la tarjeta y cuenta.',
        );
      }

      final purchases = <String, CardPurchase>{};
      final rawPaidByPurchase = <String, Map<String, dynamic>>{};
      for (final id in purchaseIds) {
        if (!_idPattern.hasMatch(id)) continue;
        final document = await transaction.get(
          '${FirestoreCardPurchasesRepository.collection}/$id',
        );
        if (!document.exists) continue;
        final purchase = FirestoreCardPurchasesRepository.decodeDocument(
          document,
        );
        if (purchase.cardId != cardId) continue;
        purchases[id] = purchase;
        rawPaidByPurchase[id] = Map<String, dynamic>.from(
          (document.data()?['paidInstallments'] as Map?) ?? const {},
        );
      }
      final recomputed = CardPaymentItem.forPeriod(
        purchases.values,
        cardId,
        DateTime(
          int.parse(payment.period.substring(0, 4)),
          int.parse(payment.period.substring(5, 7)),
        ),
      );
      if (recomputed.isEmpty ||
          jsonEncode(_canonical(recomputed)) !=
              jsonEncode(_canonical(payment.items))) {
        throw StateError(
          'Las cuotas cambiaron. Revisa nuevamente el período antes de pagar.',
        );
      }
      final nextBalance = balanceCents - totalCents;
      if (totalCents <= 0 ||
          totalCents > Usd.maxCents ||
          nextBalance.abs() > Usd.maxCents ||
          debtCents < totalCents ||
          pendingInstallments < payment.items.length) {
        throw StateError('Los saldos no permiten confirmar este pago.');
      }

      final sortedItems = [...payment.items]
        ..sort((a, b) => a.purchaseId.compareTo(b.purchaseId));
      transaction.set(path, {
        'cardId': cardId,
        'accountId': accountId,
        'date': DateTime.utc(
          payment.date.year,
          payment.date.month,
          payment.date.day,
        ),
        'period': payment.period,
        'totalCents': totalCents,
        'items': _itemsByPurchase(sortedItems),
        'status': 'confirmed',
        'fingerprint': fingerprint,
        'createdAt': ServerTimestamp.value,
        'updatedAt': ServerTimestamp.value,
      });
      for (final item in sortedItems) {
        final rawPaid = rawPaidByPurchase[item.purchaseId]!;
        rawPaid['${item.number}'] = paymentId;
        transaction.update(
          '${FirestoreCardPurchasesRepository.collection}/${item.purchaseId}',
          {
            'paidInstallments': rawPaid,
            'lastPaymentId': paymentId,
            'updatedAt': ServerTimestamp.value,
          },
        );
      }
      transaction.update(accountPath, {
        'balanceCents': nextBalance,
        'lastPaymentId': paymentId,
        'balanceOperation': 'cardPayment:$paymentId',
        'updatedAt': ServerTimestamp.value,
      });
      transaction.update(cardPath, {
        'debtCents': debtCents - totalCents,
        'pendingInstallments': pendingInstallments - payment.items.length,
        'lastPaymentId': paymentId,
        'updatedAt': ServerTimestamp.value,
      });
    });
  }

  @override
  Future<void> cancel(String id) async {
    final paymentId = _validId(id, 'Identificador de pago inválido.');
    final path = '$collection/$paymentId';

    await _store.runTransaction((transaction) async {
      final document = await transaction.get(path);
      if (!document.exists) throw StateError('El pago ya no existe.');
      final payment = CardPaymentRecord.decode(document);
      if (payment.cancelled) return;

      final cardPath =
          '${FirestoreCreditCardsRepository.collection}/${payment.cardId}';
      final accountPath = 'households/shared/accounts/${payment.accountId}';
      final card = (await transaction.get(cardPath)).data();
      if (card == null || card['archived'] != false) {
        throw StateError(
          'La tarjeta y la cuenta bancaria deben estar activas para anular.',
        );
      }
      final account = (await transaction.get(accountPath)).data();
      if (account == null || account['archived'] != false) {
        throw StateError(
          'La tarjeta y la cuenta bancaria deben estar activas para anular.',
        );
      }
      final debtCents = card['debtCents'];
      final pendingInstallments = card['pendingInstallments'];
      final balanceCents = account['balanceCents'];
      if (debtCents is! int ||
          pendingInstallments is! int ||
          balanceCents is! int) {
        throw StateError('Revisa los saldos de la tarjeta y cuenta.');
      }

      final nextBalance = balanceCents + payment.totalCents;
      final nextDebt = debtCents + payment.totalCents;
      if (nextBalance.abs() > Usd.maxCents || nextDebt > Usd.maxCents) {
        throw StateError('El saldo resultante supera el límite permitido.');
      }

      final purchaseUpdates = <String, Map<String, dynamic>>{};
      for (final item in payment.items) {
        final purchasePath =
            '${FirestoreCardPurchasesRepository.collection}/${item.purchaseId}';
        final purchaseDocument = await transaction.get(purchasePath);
        if (!purchaseDocument.exists) {
          throw StateError(
            'Las cuotas del pago no coinciden. Actualiza la lista.',
          );
        }
        final purchase = FirestoreCardPurchasesRepository.decodeDocument(
          purchaseDocument,
        );
        final marker = purchase.paidInstallments.contains(item.number);
        if (!marker) {
          throw StateError(
            'Las cuotas del pago no coinciden. Actualiza la lista.',
          );
        }
        final data = purchaseDocument.data()!;
        final rawMap = data['paidInstallments'] as Map?;
        final rawMarker = rawMap?['${item.number}'];
        if (rawMarker != paymentId) {
          throw StateError(
            'Las cuotas del pago no coinciden. Actualiza la lista.',
          );
        }
        final nextPaid = Map<String, dynamic>.from(rawMap ?? {})
          ..remove('${item.number}');
        purchaseUpdates[purchasePath] = {
          'paidInstallments': nextPaid,
          'lastPaymentId': paymentId,
          'updatedAt': ServerTimestamp.value,
        };
      }

      for (final entry in purchaseUpdates.entries) {
        transaction.update(entry.key, entry.value);
      }

      transaction.update(accountPath, {
        'balanceCents': nextBalance,
        'lastPaymentId': paymentId,
        'balanceOperation': 'cardPayment:$paymentId',
        'updatedAt': ServerTimestamp.value,
      });
      transaction.update(cardPath, {
        'debtCents': nextDebt,
        'pendingInstallments': pendingInstallments + payment.items.length,
        'lastPaymentId': paymentId,
        'updatedAt': ServerTimestamp.value,
      });
      transaction.update(path, {
        'status': 'cancelled',
        'updatedAt': ServerTimestamp.value,
        'cancelledAt': ServerTimestamp.value,
      });
    });
  }
}
