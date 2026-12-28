import 'bank.dart';
import 'movement.dart';

class CatalogsSnapshot {
  CatalogsSnapshot({
    required List<Bank> banks,
    required List<MovementCategory> categories,
    required this.fromCache,
  }) : banks = List.unmodifiable(banks),
       categories = List.unmodifiable(categories);

  final List<Bank> banks;
  final List<MovementCategory> categories;
  final bool fromCache;
}
