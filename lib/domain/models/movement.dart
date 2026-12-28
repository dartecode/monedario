import 'account.dart';

enum MovementType {
  income('Ingreso'),
  expense('Gasto');

  const MovementType(this.label);
  final String label;
}

class MovementCategory {
  const MovementCategory(
    this.name,
    this.label,
    this.type,
    this.emoji, {
    this.active = true,
  });
  static const salary = MovementCategory(
    'salary',
    'Sueldo',
    MovementType.income,
    '💼',
  );
  static const otherIncome = MovementCategory(
    'otherIncome',
    'Otros ingresos',
    MovementType.income,
    '💰',
  );
  static const groceries = MovementCategory(
    'groceries',
    'Alimentación',
    MovementType.expense,
    '🍽️',
  );
  static const housing = MovementCategory(
    'housing',
    'Hogar',
    MovementType.expense,
    '🏠',
  );
  static const transport = MovementCategory(
    'transport',
    'Transporte',
    MovementType.expense,
    '🚗',
  );
  static const health = MovementCategory(
    'health',
    'Salud',
    MovementType.expense,
    '💊',
  );
  static const leisure = MovementCategory(
    'leisure',
    'Ocio',
    MovementType.expense,
    '🎉',
  );
  static const atm = MovementCategory(
    'atm',
    'Retiro de cajero',
    MovementType.expense,
    '🏧',
  );
  static const otherExpense = MovementCategory(
    'otherExpense',
    'Otros gastos',
    MovementType.expense,
    '🛍️',
  );
  static const values = [
    salary,
    otherIncome,
    groceries,
    housing,
    transport,
    health,
    leisure,
    atm,
    otherExpense,
  ];
  final String name;
  final String label;
  final MovementType type;
  final String emoji;
  final bool active;

  static MovementCategory fromId(String id, MovementType type) =>
      values.where((c) => c.name == id).firstOrNull ??
      MovementCategory(id, 'Categoría no disponible', type, '🏷️');

  @override
  bool operator ==(Object other) =>
      other is MovementCategory && other.name == name;
  @override
  int get hashCode => name.hashCode;
}

class Movement {
  const Movement({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amountCents,
    required this.date,
    required this.category,
    required this.description,
    this.cardPaymentId,
  });

  final String id;
  final String accountId;
  final MovementType type;
  final int amountCents;
  final DateTime date;
  final MovementCategory category;
  final String description;
  final String? cardPaymentId;

  int get balanceDelta =>
      type == MovementType.income ? amountCents : -amountCents;

  String? validate() {
    if (accountId.isEmpty) return 'Selecciona una cuenta bancaria.';
    if (amountCents <= 0 || amountCents > Usd.maxCents) {
      return 'El importe debe ser mayor que cero y estar dentro del límite permitido.';
    }
    if (category.type != type) {
      return 'Selecciona una categoría del tipo de movimiento.';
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
    Movement? previous,
    Movement? next,
    required String accountId,
  }) {
    final result =
        balance -
        (previous?.accountId == accountId ? previous!.balanceDelta : 0) +
        (next?.accountId == accountId ? next!.balanceDelta : 0);
    if (result.abs() > Usd.maxCents) {
      throw StateError('El saldo resultante supera el límite permitido.');
    }
    return result;
  }
}

class MovementsSnapshot {
  MovementsSnapshot({
    required List<Movement> movements,
    required this.fromCache,
  }) : movements = List.unmodifiable(movements);

  final List<Movement> movements;
  final bool fromCache;
}
