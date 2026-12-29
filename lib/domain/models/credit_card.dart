import 'account.dart';

class CreditCardSettings {
  const CreditCardSettings({
    required this.name,
    required this.closingDay,
    required this.dueDay,
  });
  final String name;

  /// Store credit has a monthly due day and no statement closing day.
  final int? closingDay;
  bool get isStoreCredit => closingDay == null;
  final int dueDay;

  String? validate() {
    if (name.trim().isEmpty || name.trim().length > 60) {
      return 'Escribe un nombre de hasta 60 caracteres.';
    }
    final closing = closingDay;
    if ((closing != null && (closing < 1 || closing > 31)) ||
        dueDay < 1 ||
        dueDay > 31) {
      return 'Los días de corte y vencimiento deben estar entre 1 y 31.';
    }
    return null;
  }
}

class CreditCard {
  const CreditCard({
    required this.id,
    required this.settings,
    this.debtCents = 0,
    this.pendingInstallments = 0,
    this.archived = false,
    this.lastPurchaseId,
  });
  final String id;
  final CreditCardSettings settings;
  final int debtCents;
  final int pendingInstallments;
  final bool archived;
  final String? lastPurchaseId;
  bool get isStoreCredit => settings.isStoreCredit;
  String get name => settings.name;
  bool get canArchive =>
      !archived && debtCents == 0 && pendingInstallments == 0;

  String? validate() {
    final error = settings.validate();
    if (error != null) return error;
    if (debtCents < 0 || debtCents > Usd.maxCents || pendingInstallments < 0) {
      return 'La deuda o las cuotas pendientes de la tarjeta no son válidas.';
    }
    return null;
  }
}

class CreditCardsSnapshot {
  CreditCardsSnapshot({
    required List<CreditCard> cards,
    required this.fromCache,
  }) : cards = List.unmodifiable(cards);
  final List<CreditCard> cards;
  final bool fromCache;
}

class CreditCardCycle {
  const CreditCardCycle({required this.closingDate, required this.dueDate});
  final DateTime closingDate;
  final DateTime dueDate;
}
