import 'dart:async';

import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/domain/models/credit_card.dart';

class MemoryCreditCards implements CreditCardsRepository {
  final updates = StreamController<CreditCardsSnapshot>.broadcast(sync: true);
  CreditCardsSnapshot current = CreditCardsSnapshot(
    cards: [],
    fromCache: false,
  );
  int writes = 0;
  String? savedId;
  CreditCardSettings? savedSettings;
  Object? failure;
  Future<void>? pendingSave;

  void publish(List<CreditCard> cards, {bool fromCache = false}) {
    current = CreditCardsSnapshot(cards: cards, fromCache: fromCache);
    updates.add(current);
  }

  @override
  Stream<CreditCardsSnapshot> watch() => Stream.multi((controller) {
    controller.add(current);
    final subscription = updates.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = subscription.cancel;
  });
  @override
  String newId() => 'new-card';
  Future<void> _save(String id, CreditCardSettings settings) async {
    writes++;
    savedId = id;
    savedSettings = settings;
    await pendingSave;
    if (failure != null) throw failure!;
    publish([
      for (final card in current.cards)
        if (card.id != id) card,
      CreditCard(id: id, settings: settings),
    ]);
  }

  @override
  Future<void> create(String id, CreditCardSettings settings) =>
      _save(id, settings);
  @override
  Future<void> update(String id, CreditCardSettings settings) =>
      _save(id, settings);
  @override
  Future<void> archive(String id) async {
    writes++;
    if (failure != null) throw failure!;
    publish([
      for (final card in current.cards)
        CreditCard(
          id: card.id,
          settings: card.settings,
          debtCents: card.debtCents,
          pendingInstallments: card.pendingInstallments,
          archived: card.id == id || card.archived,
        ),
    ]);
  }
}
