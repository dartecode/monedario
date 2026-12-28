import '../../domain/models/account.dart';
import '../../domain/models/card_purchase.dart';
import '../../domain/models/movement.dart';
import 'credit_cards_repository.dart';
import '../services/document_store.dart';

abstract interface class CardPurchasesRepository {
  String newId();
  Stream<CardPurchasesSnapshot> watch();
  Future<void> create(CardPurchase purchase);
  Future<void> update(CardPurchase purchase);
  Future<void> delete(String id);
}

class FirestoreCardPurchasesRepository implements CardPurchasesRepository {
  const FirestoreCardPurchasesRepository(this._store);
  final DocumentStore _store;
  static const collection = 'households/shared/cardPurchases';

  @override
  String newId() => _store.newId(collection);

  static Map<String, dynamic> _fields(CardPurchase purchase) => {
    'cardId': purchase.cardId,
    'description': purchase.description.trim(),
    'category': purchase.category.name,
    'date': DateTime.utc(
      purchase.date.year,
      purchase.date.month,
      purchase.date.day,
    ),
    'totalCents': purchase.totalCents,
    'installments': purchase.installments,
    'firstMonth': DateTime.utc(
      purchase.firstMonth.year,
      purchase.firstMonth.month,
    ),
    'previouslyPaid': purchase.previouslyPaid,
  };

  static CardPurchase decodeDocument(StoreDocument document) {
    final data = document.data()!;
    return CardPurchase(
      id: document.id,
      cardId: data['cardId'] as String,
      description: data['description'] as String,
      category: MovementCategory.fromId(
        data['category'] as String,
        MovementType.expense,
      ),
      date: _calendarDate(data['date'] as DateTime),
      totalCents: data['totalCents'] as int,
      installments: data['installments'] as int,
      firstMonth: _calendarDate(data['firstMonth'] as DateTime),
      previouslyPaid: data['previouslyPaid'] as int,
      paidInstallments:
          (data['paidInstallments'] as Map?)?.keys
              .map((key) => int.parse(key as String))
              .toList() ??
          const [],
    );
  }

  static DateTime _calendarDate(DateTime value) {
    final utc = value.toUtc();
    return DateTime(utc.year, utc.month, utc.day);
  }

  @override
  Stream<CardPurchasesSnapshot> watch() => _store
      .watch(collection)
      .map(
        (snapshot) => CardPurchasesSnapshot(
          purchases: snapshot.docs.map(decodeDocument).toList()
            ..sort((a, b) {
              final date = b.date.compareTo(a.date);
              return date == 0 ? a.id.compareTo(b.id) : date;
            }),
          fromCache: snapshot.fromCache,
        ),
      );

  @override
  Future<void> create(CardPurchase purchase) => _save(purchase, creating: true);

  @override
  Future<void> update(CardPurchase purchase) =>
      _save(purchase, creating: false);

  Future<void> _save(CardPurchase purchase, {required bool creating}) async {
    if (purchase.paidInstallments.isNotEmpty) {
      throw StateError(
        'Los pagos se administran desde el pago global de la tarjeta.',
      );
    }
    final error = purchase.validate(requireActiveCategory: creating);
    if (error != null) throw StateError(error);
    await _apply(purchase.id, next: purchase, creating: creating);
  }

  @override
  Future<void> delete(String id) => _apply(id);

  Future<void> _apply(
    String id, {
    CardPurchase? next,
    bool creating = false,
  }) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,150}$').hasMatch(id)) {
      throw StateError('Identificador de compra inválido.');
    }
    final path = '$collection/$id';
    await _store.runTransaction((transaction) async {
      final existing = await transaction.get(path);
      final previous = existing.exists ? decodeDocument(existing) : null;
      if (next == null && previous == null) return;
      if (!creating && next != null && previous == null) {
        throw StateError('La compra ya no existe. Actualiza la lista.');
      }
      final fields = next == null ? null : _fields(next);
      if (creating && previous != null) {
        if (fields!.entries.every((entry) {
          final previous = existing.data()![entry.key];
          final next = entry.value;
          return previous is DateTime && next is DateTime
              ? previous.isAtSameMomentAs(next)
              : previous == next;
        })) {
          return;
        }
        throw StateError(
          'La compra ya existe con otros datos. Actualiza la lista.',
        );
      }
      if (previous != null && next != null && previous.cardId != next.cardId) {
        throw StateError('No puedes cambiar la tarjeta de esta compra.');
      }
      if (previous != null && previous.paidInstallments.isNotEmpty) {
        throw StateError(
          'Anula primero los pagos de esta compra para poder editarla o eliminarla.',
        );
      }
      final cardId = next?.cardId ?? previous!.cardId;
      final cardPath = '${FirestoreCreditCardsRepository.collection}/$cardId';
      final card = (await transaction.get(cardPath)).data();
      if (card == null || card['archived'] != false) {
        throw StateError('La tarjeta no existe o está archivada.');
      }
      if (next != null) {
        final requireActive = previous?.category.name != next.category.name;
        final category = (await transaction.get(
          'households/shared/catalogs/${next.category.name}',
        )).data();
        if (category != null
            ? category['kind'] != 'category' ||
                  category['type'] != 'expense' ||
                  (requireActive && category['active'] != true)
            : !MovementCategory.values.any(
                (c) =>
                    c.name == next.category.name &&
                    c.type == MovementType.expense,
              )) {
          throw StateError('Selecciona una categoría de gasto activa.');
        }
      }
      final debt =
          (card['debtCents'] as int) -
          (previous?.remainingCents ?? 0) +
          (next?.remainingCents ?? 0);
      final pending =
          (card['pendingInstallments'] as int) -
          (previous?.pendingInstallments ?? 0) +
          (next?.pendingInstallments ?? 0);
      if (debt < 0 || debt > Usd.maxCents || pending < 0) {
        throw StateError('La deuda resultante supera el límite permitido.');
      }
      if (next == null) {
        transaction.delete(path);
      } else {
        transaction.set(path, {
          ...fields!,
          'createdAt': existing.data()?['createdAt'] ?? ServerTimestamp.value,
          'updatedAt': ServerTimestamp.value,
        });
      }
      transaction.update(cardPath, {
        'debtCents': debt,
        'pendingInstallments': pending,
        'lastPurchaseId': id,
        'updatedAt': ServerTimestamp.value,
      });
    });
  }
}
