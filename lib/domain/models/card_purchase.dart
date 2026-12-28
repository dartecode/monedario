import 'account.dart';
import 'movement.dart';

/// Amounts are distributed in cents: the first remainder installments get +1.
class CardPurchase {
  CardPurchase({
    required this.id,
    required this.cardId,
    required this.description,
    required this.category,
    required this.date,
    required this.totalCents,
    required this.installments,
    required this.firstMonth,
    this.previouslyPaid = 0,
    List<int> paidInstallments = const [],
  }) : paidInstallments = List.unmodifiable(paidInstallments);

  final String id;
  final String cardId;
  final String description;
  final MovementCategory category;
  final DateTime date;
  final int totalCents;
  final int installments;

  /// Calendar month of the first installment's due date, including past ones.
  final DateTime firstMonth;
  final int previouslyPaid;
  final List<int> paidInstallments;
  int get paidCount => previouslyPaid + paidInstallments.length;
  bool isPaid(int number) =>
      number <= previouslyPaid || paidInstallments.contains(number);
  int? get nextPending {
    for (var number = previouslyPaid + 1; number <= installments; number++) {
      if (!isPaid(number)) return number;
    }
    return null;
  }

  int get pendingInstallments => installments - paidCount;
  int get remainingCents =>
      totalCents -
      (totalCents ~/ installments) * previouslyPaid -
      (previouslyPaid < totalCents % installments
          ? previouslyPaid
          : totalCents % installments) -
      paidInstallments.fold<int>(0, (sum, number) => sum + amountFor(number));

  int amountFor(int number) {
    if (number < 1 || number > installments) {
      throw RangeError.range(number, 1, installments);
    }
    return totalCents ~/ installments +
        (number <= totalCents % installments ? 1 : 0);
  }

  DateTime monthFor(int number) {
    if (number < 1 || number > installments) {
      throw RangeError.range(number, 1, installments);
    }
    return DateTime(firstMonth.year, firstMonth.month + number - 1);
  }

  String? validate({bool requireActiveCategory = true}) {
    final identifier = RegExp(r'^[a-zA-Z0-9_-]{1,150}$');
    if (!identifier.hasMatch(id) || !identifier.hasMatch(cardId)) {
      return 'Selecciona una tarjeta válida.';
    }
    if (description.trim().isEmpty || description.trim().length > 200) {
      return 'Escribe una descripción de hasta 200 caracteres.';
    }
    if (totalCents <= 0 || totalCents > Usd.maxCents) {
      return 'El importe debe ser mayor que cero y estar dentro del límite permitido.';
    }
    if (installments < 1 || installments > 120 || installments > totalCents) {
      return 'Elige entre 1 y 120 cuotas, de al menos un centavo cada una.';
    }
    if (previouslyPaid < 0 || previouslyPaid > installments) {
      return 'Las cuotas ya pagadas deben estar entre cero y el total de cuotas.';
    }
    if (paidInstallments.toSet().length != paidInstallments.length ||
        paidInstallments.any(
          (number) => number <= previouslyPaid || number > installments,
        )) {
      return 'Las cuotas pagadas no coinciden con el plan de la compra.';
    }
    if (category.type != MovementType.expense ||
        (requireActiveCategory && !category.active) ||
        !identifier.hasMatch(category.name)) {
      return 'Selecciona una categoría de gasto activa.';
    }
    if (date.year < 1900 ||
        date.year > 2100 ||
        firstMonth.year < 1900 ||
        firstMonth.year > 2100 ||
        firstMonth.day != 1 ||
        firstMonth.hour != 0 ||
        firstMonth.minute != 0 ||
        firstMonth.second != 0 ||
        firstMonth.millisecond != 0 ||
        firstMonth.microsecond != 0 ||
        monthFor(installments).year > 2100) {
      return 'Selecciona fechas y un plan de cuotas entre 1900 y 2100.';
    }
    if (firstMonth.year * 12 + firstMonth.month < date.year * 12 + date.month) {
      return 'La primera cuota no puede ser anterior al mes de compra.';
    }
    return null;
  }
}

class CardPurchasesSnapshot {
  CardPurchasesSnapshot({
    required List<CardPurchase> purchases,
    required this.fromCache,
  }) : purchases = List.unmodifiable(purchases);
  final List<CardPurchase> purchases;
  final bool fromCache;
}
