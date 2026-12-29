class PaymentDue {
  const PaymentDue({required this.id, required this.title, required this.date});
  final String id;
  final String title;
  final DateTime date;

  Iterable<DateTime> reminders(DateTime now) sync* {
    for (final days in [7, 3, 1]) {
      // Ecuador continental is UTC-5. 20:00 local is 01:00 UTC next day.
      final at = DateTime.utc(date.year, date.month, date.day - days + 1, 1);
      if (at.isAfter(now)) yield at;
    }
  }
}
