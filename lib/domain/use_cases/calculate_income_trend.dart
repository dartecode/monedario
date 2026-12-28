import '../models/dashboard_report.dart';
import '../models/income_trend.dart';
import '../models/movement.dart';

class CalculateIncomeTrend {
  const CalculateIncomeTrend();

  IncomeTrendData call({
    required Iterable<Movement> movements,
    required DashboardRange range,
    String? accountId,
  }) {
    final byDay = <DateTime, int>{};
    for (final movement in movements) {
      if (movement.type != MovementType.income ||
          !range.contains(movement.date) ||
          (accountId != null && movement.accountId != accountId)) {
        continue;
      }
      final day = DateTime(
        movement.date.year,
        movement.date.month,
        movement.date.day,
      );
      byDay.update(
        day,
        (value) => value + movement.amountCents,
        ifAbsent: () => movement.amountCents,
      );
    }
    final days = byDay.keys.toList()..sort();
    var total = 0;
    final points = <IncomePoint>[IncomePoint(range.start, 0)];
    for (final day in days) {
      total += byDay[day]!;
      points.add(IncomePoint(day, total));
    }
    points.add(IncomePoint(range.endExclusive, total));
    return IncomeTrendData(range: range, points: points, totalCents: total);
  }
}
