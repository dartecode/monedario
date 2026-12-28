import 'movement.dart';
import 'transfer.dart';

class MovementDayGroup {
  MovementDayGroup(
    this.date,
    List<Movement> movements, {
    List<BankTransfer> transfers = const [],
  }) : movements = List.unmodifiable(movements),
       transfers = List.unmodifiable(transfers);
  final DateTime date;
  final List<Movement> movements;
  final List<BankTransfer> transfers;
  List<HistoryEntry> get entries => List.unmodifiable(
    [
      for (final movement in movements) HistoryEntry(movement: movement),
      for (final transfer in transfers) HistoryEntry(transfer: transfer),
    ]..sort((a, b) {
      final date = b.date.compareTo(a.date);
      return date == 0 ? a.id.compareTo(b.id) : date;
    }),
  );
  int get netCents =>
      movements.fold(0, (total, movement) => total + movement.balanceDelta);

  static List<MovementDayGroup> group(
    List<Movement> movements, {
    List<BankTransfer> transfers = const [],
  }) {
    final days = <DateTime, List<Movement>>{};
    final transferDays = <DateTime, List<BankTransfer>>{};
    for (final movement in movements) {
      final day = DateTime(
        movement.date.year,
        movement.date.month,
        movement.date.day,
      );
      (days[day] ??= []).add(movement);
    }
    for (final transfer in transfers) {
      final day = DateTime(
        transfer.date.year,
        transfer.date.month,
        transfer.date.day,
      );
      (transferDays[day] ??= []).add(transfer);
    }
    final dates = {...days.keys, ...transferDays.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    return List.unmodifiable([
      for (final date in dates)
        MovementDayGroup(
          date,
          days[date] ?? [],
          transfers: transferDays[date] ?? [],
        ),
    ]);
  }
}

class HistoryEntry {
  const HistoryEntry({this.movement, this.transfer})
    : assert((movement == null) != (transfer == null));
  final Movement? movement;
  final BankTransfer? transfer;
  DateTime get date => movement?.date ?? transfer!.date;
  String get id => movement == null
      ? 'transfer:${transfer!.id}'
      : 'movement:${movement!.id}';
}
