import '../../domain/models/credit_card.dart';

abstract final class CreditCardRecord {
  static CreditCard decode(String id, Map<String, dynamic> data) {
    if (!data.containsKey('closingDay')) {
      throw const FormatException('Falta el día de corte.');
    }
    final card = CreditCard(
      id: id,
      settings: CreditCardSettings(
        name: data['name'] as String,
        closingDay: data['closingDay'] as int?,
        dueDay: data['dueDay'] as int,
      ),
      debtCents: data['debtCents'] as int,
      pendingInstallments: data['pendingInstallments'] as int,
      archived: data['archived'] as bool,
      lastPurchaseId: data['lastPurchaseId'] as String?,
    );
    final error = card.validate();
    if (error != null) throw FormatException(error);
    return card;
  }

  static Map<String, dynamic> settings(CreditCardSettings settings) => {
    'name': settings.name.trim(),
    'closingDay': settings.closingDay,
    'dueDay': settings.dueDay,
  };
}
