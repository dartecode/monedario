import 'dart:async';

import 'package:monedario/data/repositories/card_purchases_repository.dart';
import 'package:monedario/domain/models/card_purchase.dart';

class MemoryCardPurchases implements CardPurchasesRepository {
  final updates = StreamController<CardPurchasesSnapshot>.broadcast(sync: true);
  CardPurchasesSnapshot current = CardPurchasesSnapshot(
    purchases: [],
    fromCache: false,
  );
  int writes = 0;
  CardPurchase? saved;
  Object? failure;
  Future<void>? pendingSave;

  void publish(List<CardPurchase> purchases, {bool fromCache = false}) {
    current = CardPurchasesSnapshot(purchases: purchases, fromCache: fromCache);
    updates.add(current);
  }

  @override
  String newId() => 'new-purchase';
  @override
  Stream<CardPurchasesSnapshot> watch() => Stream.multi((controller) {
    controller.add(current);
    final subscription = updates.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = subscription.cancel;
  });
  @override
  Future<void> create(CardPurchase purchase) async {
    writes++;
    saved = purchase;
    await pendingSave;
    if (failure != null) throw failure!;
    publish([...current.purchases.where((p) => p.id != purchase.id), purchase]);
  }

  @override
  Future<void> update(CardPurchase purchase) => create(purchase);

  @override
  Future<void> delete(String id) async {
    writes++;
    await pendingSave;
    if (failure != null) throw failure!;
    publish(current.purchases.where((purchase) => purchase.id != id).toList());
  }
}
