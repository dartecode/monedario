import 'card_purchase.dart';
import 'movement.dart';

String paymentMonthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
String paymentDateKey(DateTime date) =>
    '${paymentMonthKey(date)}-${date.day.toString().padLeft(2, '0')}';

class CardPaymentItem {
  const CardPaymentItem({
    required this.purchaseId,
    required this.number,
    required this.amountCents,
    required this.category,
    required this.description,
  });
  final String purchaseId;
  final int number;
  final int amountCents;
  final MovementCategory category;
  final String description;
  Map<String, dynamic> toMap() => {
    'purchaseId': purchaseId,
    'number': number,
    'amountCents': amountCents,
    'category': category.name,
    'description': description,
  };

  static List<CardPaymentItem> forPeriod(
    Iterable<CardPurchase> purchases,
    String cardId,
    DateTime month,
  ) => List.unmodifiable([
    for (final purchase in purchases.where((p) => p.cardId == cardId))
      if ((month.year - purchase.firstMonth.year) * 12 +
              month.month -
              purchase.firstMonth.month +
              1
          case final number
          when number >= 1 &&
              number <= purchase.installments &&
              !purchase.isPaid(number))
        CardPaymentItem(
          purchaseId: purchase.id,
          number: number,
          amountCents: purchase.amountFor(number),
          category: purchase.category,
          description: purchase.description,
        ),
  ]);
}

class CardPayment {
  CardPayment({
    required this.id,
    required this.cardId,
    required this.accountId,
    required this.date,
    required this.period,
    required this.totalCents,
    required List<CardPaymentItem> items,
    this.cancelled = false,
  }) : items = List.unmodifiable(items);
  final String id;
  final String cardId;
  final String accountId;
  final DateTime date;
  final String period;
  final int totalCents;
  final List<CardPaymentItem> items;
  final bool cancelled;

  List<Movement> get expenses => cancelled
      ? const []
      : List.unmodifiable([
          for (final item in items)
            Movement(
              id: 'payment:$id:${item.purchaseId}',
              accountId: accountId,
              type: MovementType.expense,
              amountCents: item.amountCents,
              date: date,
              category: item.category,
              description:
                  'Pago de crédito · ${item.description} · cuota ${item.number}',
              cardPaymentId: id,
            ),
        ]);
}

class CardPaymentsSnapshot {
  CardPaymentsSnapshot({
    required List<CardPayment> payments,
    required this.fromCache,
  }) : payments = List.unmodifiable(payments);
  final List<CardPayment> payments;
  final bool fromCache;
}
