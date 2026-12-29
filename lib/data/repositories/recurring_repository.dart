import '../../domain/models/account.dart';
import '../../domain/models/movement.dart';
import '../../domain/models/recurring_expense.dart';
import '../services/document_store.dart';

class RecurringRepository {
  RecurringRepository(this.store);
  final DocumentStore store;
  static const collection = 'households/shared/recurringExpenses';
  String newId() => store.newId(collection);

  Stream<({List<RecurringExpense> items, bool cached})> watch() => store
      .watch(collection)
      .map(
        (snapshot) => (
          cached: snapshot.fromCache,
          items: List<RecurringExpense>.unmodifiable(
            snapshot.docs.map((doc) {
              final data = doc.data()!;
              final date = (data['firstDue'] as DateTime).toUtc();
              return RecurringExpense(
                id: doc.id,
                name: data['name'],
                category: MovementCategory.fromId(
                  data['category'],
                  MovementType.expense,
                ),
                firstDue: DateTime(date.year, date.month, date.day),
                amountCents: data['amountCents'],
                frequency: Frequency.values.byName(data['frequency']),
                status: SeriesStatus.values.byName(data['status']),
              );
            }),
          ),
        ),
      );

  Future<void> create(RecurringExpense item) async {
    if (item.name.trim().isEmpty ||
        item.name.length > 80 ||
        item.category.type != MovementType.expense ||
        !item.category.active ||
        item.firstDue.year < 1900 ||
        item.firstDue.year > 2100 ||
        (item.amountCents != null &&
            (item.amountCents! <= 0 || item.amountCents! > Usd.maxCents))) {
      throw StateError(
        'Revisa el nombre, la categoría, la fecha y el importe.',
      );
    }
    final path = '$collection/${item.id}';
    await store.runTransaction((tx) async {
      if ((await tx.get(path)).exists) {
        throw StateError('Este gasto ya existe.');
      }
      final date = item.firstDue;
      tx.set(path, {
        'name': item.name,
        'category': item.category.name,
        'frequency': item.frequency.name,
        'amountCents': item.amountCents,
        'firstDue': DateTime.utc(date.year, date.month, date.day),
        'status': 'active',
        'updatedAt': ServerTimestamp.value,
      });
    });
  }

  Future<void> change(RecurringExpense item, SeriesStatus status) =>
      store.runTransaction((tx) async {
        final path = '$collection/${item.id}';
        final existing = (await tx.get(path)).data();
        if (existing?['status'] != item.status.name ||
            item.status == SeriesStatus.ended) {
          throw StateError('La recurrencia cambió. Actualiza la lista.');
        }
        tx.update(path, {
          'status': status.name,
          'updatedAt': ServerTimestamp.value,
        });
      });
}
