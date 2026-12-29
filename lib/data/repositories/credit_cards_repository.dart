import '../../domain/models/credit_card.dart';
import '../models/credit_card_record.dart';
import '../services/document_store.dart';

abstract interface class CreditCardsRepository {
  Stream<CreditCardsSnapshot> watch();
  String newId();
  Future<void> create(String id, CreditCardSettings settings);
  Future<void> update(String id, CreditCardSettings settings);
  Future<void> archive(String id);
}

class FirestoreCreditCardsRepository implements CreditCardsRepository {
  const FirestoreCreditCardsRepository(this._store);
  final DocumentStore _store;
  static const collection = 'households/shared/creditCards';

  @override
  String newId() => _store.newId(collection);

  @override
  Stream<CreditCardsSnapshot> watch() => _store
      .watch(collection)
      .map(
        (snapshot) => CreditCardsSnapshot(
          cards:
              snapshot.docs
                  .map(
                    (document) =>
                        CreditCardRecord.decode(document.id, document.data()!),
                  )
                  .toList()
                ..sort((a, b) {
                  final name = a.name.toLowerCase().compareTo(
                    b.name.toLowerCase(),
                  );
                  return name == 0 ? a.id.compareTo(b.id) : name;
                }),
          fromCache: snapshot.fromCache,
        ),
      );

  String _path(String id) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,150}$').hasMatch(id)) {
      throw StateError('Identificador de tarjeta inválido.');
    }
    return '$collection/$id';
  }

  void _validate(CreditCardSettings settings) {
    final error = settings.validate();
    if (error != null) throw StateError(error);
  }

  @override
  Future<void> create(String id, CreditCardSettings settings) async {
    _validate(settings);
    final path = _path(id);
    await _store.runTransaction((transaction) async {
      final existing = await transaction.get(path);
      if (existing.exists) {
        final previous = CreditCardRecord.decode(id, existing.data()!);
        if (!previous.archived &&
            previous.name == settings.name.trim() &&
            previous.settings.closingDay == settings.closingDay &&
            previous.settings.dueDay == settings.dueDay) {
          return;
        }
        throw StateError('La tarjeta ya existe. Actualiza la lista.');
      }
      transaction.set(path, {
        ...CreditCardRecord.settings(settings),
        'currency': 'USD',
        'debtCents': 0,
        'pendingInstallments': 0,
        'archived': false,
        'createdAt': ServerTimestamp.value,
        'updatedAt': ServerTimestamp.value,
      });
    });
  }

  @override
  Future<void> update(String id, CreditCardSettings settings) async {
    _validate(settings);
    await _change(id, (card) {
      if (card.isStoreCredit != settings.isStoreCredit) {
        throw StateError('No puedes cambiar el tipo de crédito.');
      }
      return CreditCardRecord.settings(settings);
    });
  }

  @override
  Future<void> archive(String id) => _change(id, (card) {
    if (!card.canArchive) {
      throw StateError(
        'Solo puedes archivar una tarjeta sin deuda ni cuotas pendientes.',
      );
    }
    return {'archived': true};
  }, allowArchivedRetry: true);

  Future<void> _change(
    String id,
    Map<String, dynamic> Function(CreditCard) change, {
    bool allowArchivedRetry = false,
  }) async {
    final path = _path(id);
    await _store.runTransaction((transaction) async {
      final document = await transaction.get(path);
      if (!document.exists) {
        throw StateError('La tarjeta ya no existe. Actualiza la lista.');
      }
      final card = CreditCardRecord.decode(id, document.data()!);
      if (card.archived) {
        if (allowArchivedRetry) return;
        throw StateError('La tarjeta está archivada.');
      }
      transaction.update(path, {
        ...change(card),
        'updatedAt': ServerTimestamp.value,
      });
    });
  }
}
