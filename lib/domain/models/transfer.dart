import 'account.dart';

class BankTransfer {
  const BankTransfer({
    required this.id,
    required this.sourceId,
    required this.destinationId,
    required this.amountCents,
    required this.date,
    required this.description,
  });

  final String id;
  final String sourceId;
  final String destinationId;
  final int amountCents;
  final DateTime date;
  final String description;

  int effectOn(String accountId) => accountId == sourceId
      ? -amountCents
      : accountId == destinationId
      ? amountCents
      : 0;

  String? validate() {
    if (sourceId.isEmpty || destinationId.isEmpty) {
      return 'Selecciona las cuentas de origen y destino.';
    }
    if (sourceId == destinationId) {
      return 'El origen y el destino deben ser diferentes.';
    }
    if (amountCents <= 0 || amountCents > Usd.maxCents) {
      return 'Ingresa un importe mayor que cero dentro del límite permitido.';
    }
    if (date.year < 1900 || date.year > 2100) {
      return 'Selecciona una fecha entre 1900 y 2100.';
    }
    if (description.length > 200) {
      return 'La descripción admite hasta 200 caracteres.';
    }
    return null;
  }

  static int adjustedBalance(
    int balance, {
    required String accountId,
    BankTransfer? previous,
    BankTransfer? next,
  }) {
    final result =
        balance -
        (previous?.effectOn(accountId) ?? 0) +
        (next?.effectOn(accountId) ?? 0);
    if (result.abs() > Usd.maxCents) {
      throw StateError('El saldo resultante supera el límite permitido.');
    }
    return result;
  }
}

class TransfersSnapshot {
  TransfersSnapshot({
    required List<BankTransfer> transfers,
    required this.fromCache,
  }) : transfers = List.unmodifiable(transfers);
  final List<BankTransfer> transfers;
  final bool fromCache;
}
