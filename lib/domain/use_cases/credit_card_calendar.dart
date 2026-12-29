import '../models/credit_card.dart';

class CreditCardCalendar {
  const CreditCardCalendar();

  CreditCardCycle nextCycle(CreditCardSettings settings, DateTime reference) {
    final error = settings.validate();
    if (error != null) throw StateError(error);
    final closingDay = settings.closingDay;
    if (closingDay == null) throw StateError('El almacén no tiene corte.');
    final today = DateTime(reference.year, reference.month, reference.day);
    var closing = _date(today.year, today.month, closingDay);
    if (closing.isBefore(today)) {
      closing = _date(today.year, today.month + 1, closingDay);
    }
    var due = _date(closing.year, closing.month, settings.dueDay);
    if (!due.isAfter(closing)) {
      due = _date(closing.year, closing.month + 1, settings.dueDay);
    }
    return CreditCardCycle(closingDate: closing, dueDate: due);
  }

  DateTime dueDateForPeriod(CreditCardSettings settings, DateTime month) =>
      _date(month.year, month.month, settings.dueDay);

  DateTime _date(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }
}
