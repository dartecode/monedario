import '../../domain/models/card_payment.dart';
import '../../domain/models/movement.dart';
import '../services/document_store.dart';

class CardPaymentRecord {
  static CardPayment decode(StoreDocument document) {
    final data = document.data()!;
    final utc = (data['date'] as DateTime).toUtc();
    final rawItems = data['items'];
    final items = <CardPaymentItem>[];
    if (rawItems is Map) {
      for (final entry in rawItems.entries) {
        final raw = entry.value as Map;
        items.add(
          CardPaymentItem(
            purchaseId: entry.key as String,
            number: raw['number'] as int,
            amountCents: raw['amountCents'] as int,
            category: MovementCategory.fromId(
              raw['category'] as String,
              MovementType.expense,
            ),
            description: raw['description'] as String,
          ),
        );
      }
    } else if (rawItems is List) {
      for (final raw in rawItems) {
        items.add(
          CardPaymentItem(
            purchaseId: raw['purchaseId'] as String,
            number: raw['number'] as int,
            amountCents: raw['amountCents'] as int,
            category: MovementCategory.fromId(
              raw['category'] as String,
              MovementType.expense,
            ),
            description: raw['description'] as String,
          ),
        );
      }
    }
    items.sort((a, b) => a.purchaseId.compareTo(b.purchaseId));
    return CardPayment(
      id: document.id,
      cardId: data['cardId'] as String,
      accountId: data['accountId'] as String,
      date: DateTime(utc.year, utc.month, utc.day),
      period: data['period'] as String,
      totalCents: data['totalCents'] as int,
      cancelled: data['status'] == 'cancelled',
      items: items,
    );
  }
}
