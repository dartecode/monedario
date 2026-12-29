import 'package:monedario/domain/models/payment_due.dart';
import 'package:monedario/domain/models/recurring_expense.dart';

import '../../credit_cards/view_models/credit_cards_view_model.dart';
import '../../recurring/view_models/recurring_view_model.dart';

enum DueType {
  recurring('Recurrentes'),
  card('Tarjetas'),
  store('Almacenes');

  const DueType(this.label);
  final String label;
}

DueType typeOfDue(PaymentDue due) => switch (due) {
  CardDue(:final card) => card.isStoreCredit ? DueType.store : DueType.card,
  _ => DueType.recurring,
};

class DuesViewModel {
  DuesViewModel(this.model);
  final RecurringViewModel model;
  CreditCardsViewModel get cards => model.cards;
  DateTime get today => model.today;
  bool get loading =>
      model.loading ||
      model.movements.loading ||
      cards.loading ||
      cards.purchasesLoading;
  String? get error =>
      model.error ??
      model.movements.error ??
      cards.error ??
      cards.purchasesError;
  bool get cached =>
      model.cached ||
      model.movements.fromCache ||
      cards.fromCache ||
      cards.purchasesFromCache;
  void retry() {
    if (model.error != null) model.retry();
    if (model.movements.error != null) model.movements.retry();
    if (cards.error != null) cards.retry();
    if (cards.purchasesError != null) cards.retryPurchases();
  }

  List<PaymentDue> get overview =>
      [...model.pending, ...cards.pendingDues]..sort(_compare);
  static int _compare(PaymentDue a, PaymentDue b) =>
      a.date.compareTo(b.date) != 0
      ? a.date.compareTo(b.date)
      : a.id.compareTo(b.id);

  int? amount(PaymentDue due) {
    if (due is ExpenseDue) return due.series.amountCents;
    final bill = due as CardDue;
    return cards
        .itemsFor(bill.card.id, bill.period)
        .fold<int>(0, (sum, item) => sum + item.amountCents);
  }

  ({int total, int variables}) summarize(List<PaymentDue> monthly) {
    final amounts = monthly.map(amount).toList();
    return (
      total: amounts.nonNulls.fold<int>(0, (a, b) => a + b),
      variables: amounts.where((a) => a == null).length,
    );
  }

  List<PaymentDue> schedule({DateTime? month, DueType? type}) {
    final end = month == null
        ? DateTime(today.year, today.month, today.day + 30)
        : DateTime(month.year, month.month + 1, 0);
    return [
      for (final due in <PaymentDue>[
        ...model.pendingThrough(end),
        ...cards.pendingDues,
      ])
        if (!due.date.isAfter(end) &&
            (month == null || !due.date.isBefore(month)) &&
            (type == null || typeOfDue(due) == type))
          due,
    ]..sort(_compare);
  }
}
