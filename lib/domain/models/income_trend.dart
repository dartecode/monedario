import 'dashboard_report.dart';

class IncomePoint {
  const IncomePoint(this.date, this.cents);
  final DateTime date;
  final int cents;
}

class IncomeTrendData {
  IncomeTrendData({
    required this.range,
    required List<IncomePoint> points,
    required this.totalCents,
  }) : points = List.unmodifiable(points);
  final DashboardRange range;
  final List<IncomePoint> points;
  final int totalCents;
}
