import 'payment_due.dart';
import 'movement.dart';

enum Frequency {
  weekly('Semanal'),
  monthly('Mensual'),
  yearly('Anual');

  const Frequency(this.label);
  final String label;
}

enum SeriesStatus { active, paused, ended }

class RecurringExpense {
  const RecurringExpense({
    required this.id,
    required this.name,
    required this.category,
    required this.amountCents,
    required this.firstDue,
    required this.frequency,
    this.status = SeriesStatus.active,
  });
  final String id;
  final String name;
  final MovementCategory category;
  final int? amountCents;
  final DateTime firstDue;
  final Frequency frequency;
  final SeriesStatus status;

  // Always anchor to the original day so February never shifts March.
  DateTime dateAt(int index) {
    final d = firstDue;
    if (frequency == Frequency.weekly) {
      return DateTime(d.year, d.month, d.day + 7 * index);
    }
    final month = d.month + index * (frequency == Frequency.monthly ? 1 : 12);
    final last = DateTime(d.year, month + 1, 0);
    return DateTime(last.year, last.month, d.day.clamp(1, last.day));
  }

  Iterable<ExpenseDue> pending(
    Set<String> paid,
    DateTime today, {
    int upcoming = 1,
  }) sync* {
    if (status != SeriesStatus.active) return;
    var remaining = upcoming;
    for (var i = 0; remaining > 0; i++) {
      final date = dateAt(i);
      if (date.year > 2100) return;
      final due = ExpenseDue(this, date);
      if (paid.contains(due.id)) continue;
      yield due;
      if (date.isAfter(today)) remaining--;
    }
  }
}

class ExpenseDue extends PaymentDue {
  ExpenseDue(this.series, DateTime date)
    : super(
        id: 'rec_${series.id}_${date.year * 10000 + date.month * 100 + date.day}',
        title: series.name,
        date: date,
      );
  final RecurringExpense series;
}
