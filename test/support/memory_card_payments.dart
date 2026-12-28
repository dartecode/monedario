import 'dart:async';

import 'package:monedario/data/repositories/card_payments_repository.dart';
import 'package:monedario/domain/models/card_payment.dart';

class MemoryCardPayments implements CardPaymentsRepository {
  final updates = StreamController<CardPaymentsSnapshot>.broadcast(sync: true);
  CardPaymentsSnapshot current = CardPaymentsSnapshot(
    payments: [],
    fromCache: false,
  );
  int writes = 0;
  int _nextId = 0;
  CardPayment? saved;
  Object? failure;
  Future<void>? pendingSave;
  void publish(List<CardPayment> payments, {bool fromCache = false}) {
    current = CardPaymentsSnapshot(payments: payments, fromCache: fromCache);
    updates.add(current);
  }

  @override
  String newId() => 'payment-${_nextId++}';
  @override
  Stream<CardPaymentsSnapshot> watch() => Stream.multi((controller) {
    controller.add(current);
    final subscription = updates.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = subscription.cancel;
  });
  @override
  Future<void> confirm(
    CardPayment payment, {
    required List<String> purchaseIds,
    String? expectedLastPurchaseId,
  }) async {
    writes++;
    saved = payment;
    await pendingSave;
    if (failure != null) throw failure!;
    publish([...current.payments.where((p) => p.id != payment.id), payment]);
  }

  @override
  Future<void> cancel(String id) async {
    writes++;
    await pendingSave;
    if (failure != null) throw failure!;
    publish([
      for (final p in current.payments)
        CardPayment(
          id: p.id,
          cardId: p.cardId,
          accountId: p.accountId,
          date: p.date,
          period: p.period,
          totalCents: p.totalCents,
          items: p.items,
          cancelled: p.cancelled || p.id == id,
        ),
    ]);
  }
}
