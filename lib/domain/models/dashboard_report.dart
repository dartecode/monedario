import 'movement.dart';

/// Calendar dates, with an inclusive start and an exclusive end. Operation
/// dates (not creation timestamps) determine when money is recognized.
class DashboardRange {
  DashboardRange(DateTime start, DateTime endExclusive)
    : start = DateTime(start.year, start.month, start.day),
      endExclusive = DateTime(
        endExclusive.year,
        endExclusive.month,
        endExclusive.day,
      ) {
    if (!this.endExclusive.isAfter(this.start)) {
      throw ArgumentError('El período debe contener al menos un día.');
    }
  }

  factory DashboardRange.month(DateTime anchor) => DashboardRange(
    DateTime(anchor.year, anchor.month),
    DateTime(anchor.year, anchor.month + 1),
  );
  factory DashboardRange.year(DateTime anchor) =>
      DashboardRange(DateTime(anchor.year), DateTime(anchor.year + 1));
  factory DashboardRange.sixMonths(DateTime anchor) {
    final start = DateTime(anchor.year, anchor.month - 5);
    final minimum = DateTime(1900);
    return DashboardRange(
      start.isBefore(minimum) ? minimum : start,
      DateTime(anchor.year, anchor.month + 1),
    );
  }
  factory DashboardRange.inclusive(DateTime start, DateTime end) =>
      DashboardRange(start, DateTime(end.year, end.month, end.day + 1));

  final DateTime start;
  final DateTime endExclusive;
  DateTime get endInclusive =>
      DateTime(endExclusive.year, endExclusive.month, endExclusive.day - 1);
  bool contains(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(start) && day.isBefore(endExclusive);
  }
}

class CategoryTotal {
  const CategoryTotal({required this.category, required this.amountCents});
  final MovementCategory category;
  final int amountCents;
}

class MonthlyTotal {
  const MonthlyTotal({
    required this.month,
    required this.incomeCents,
    required this.expenseCents,
  });
  final DateTime month;
  final int incomeCents;
  final int expenseCents;
}

class DashboardReport {
  DashboardReport._({
    required this.range,
    required this.incomeCents,
    required this.expenseCents,
    required this.movementCount,
    required List<CategoryTotal> incomeCategories,
    required List<CategoryTotal> expenseCategories,
    required List<MonthlyTotal> months,
  }) : incomeCategories = List.unmodifiable(incomeCategories),
       expenseCategories = List.unmodifiable(expenseCategories),
       months = List.unmodifiable(months);

  final DashboardRange range;
  final int incomeCents;
  final int expenseCents;
  final int movementCount;
  final List<CategoryTotal> incomeCategories;
  final List<CategoryTotal> expenseCategories;
  final List<MonthlyTotal> months;
  int get netCents => incomeCents - expenseCents;

  /// Only paid bank movements enter reports. Opening balances and transfers
  /// have separate models, so neither can accidentally become income/expense.
  factory DashboardReport.calculate({
    required Iterable<Movement> movements,
    required DashboardRange range,
    String? accountId,
  }) {
    var income = 0;
    var expense = 0;
    var count = 0;
    final incomeGroups = <String, CategoryTotal>{};
    final expenseGroups = <String, CategoryTotal>{};
    final monthly = <DateTime, MonthlyTotal>{};
    for (
      var month = DateTime(range.start.year, range.start.month);
      month.isBefore(range.endExclusive);
      month = DateTime(month.year, month.month + 1)
    ) {
      monthly[month] = MonthlyTotal(
        month: month,
        incomeCents: 0,
        expenseCents: 0,
      );
    }
    for (final movement in movements) {
      if ((accountId != null && movement.accountId != accountId) ||
          !range.contains(movement.date)) {
        continue;
      }
      count++;
      final isIncome = movement.type == MovementType.income;
      if (isIncome) {
        income += movement.amountCents;
      } else {
        expense += movement.amountCents;
      }
      final groups = isIncome ? incomeGroups : expenseGroups;
      groups[movement.category.name] = CategoryTotal(
        category: movement.category,
        amountCents:
            (groups[movement.category.name]?.amountCents ?? 0) +
            movement.amountCents,
      );
      final month = DateTime(movement.date.year, movement.date.month);
      final previous = monthly[month]!;
      monthly[month] = MonthlyTotal(
        month: month,
        incomeCents:
            previous.incomeCents + (isIncome ? movement.amountCents : 0),
        expenseCents:
            previous.expenseCents + (isIncome ? 0 : movement.amountCents),
      );
    }
    List<CategoryTotal> sorted(Map<String, CategoryTotal> groups) =>
        groups.values.toList()..sort((a, b) {
          final amount = b.amountCents.compareTo(a.amountCents);
          return amount == 0
              ? a.category.name.compareTo(b.category.name)
              : amount;
        });
    return DashboardReport._(
      range: range,
      incomeCents: income,
      expenseCents: expense,
      movementCount: count,
      incomeCategories: sorted(incomeGroups),
      expenseCategories: sorted(expenseGroups),
      months: monthly.values.toList(),
    );
  }
}
