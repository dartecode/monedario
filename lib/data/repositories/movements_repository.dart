import '../../domain/models/movement.dart';
import '../services/document_store.dart';
import '../models/card_payment_record.dart';
import 'card_payments_repository.dart';

abstract class MovementsRepository {
  Stream<MovementsSnapshot> watch();
  String newId();
  Future<void> save(Movement movement, {required bool creating});
  Future<void> delete(String id);
}

class FirestoreMovementsRepository implements MovementsRepository {
  FirestoreMovementsRepository(this._store);
  final DocumentStore _store;

  static const _movements = 'households/shared/movements';
  static const _accounts = 'households/shared/accounts';

  static Movement _decode(StoreDocument document) {
    final data = document.data()!;
    return Movement(
      id: document.id,
      accountId: data['accountId'] as String,
      type: MovementType.values.byName(data['type'] as String),
      amountCents: data['amountCents'] as int,
      date: data['date'] as DateTime,
      category: MovementCategory.fromId(
        data['category'] as String,
        MovementType.values.byName(data['type'] as String),
      ),
      description: data['description'] as String,
    );
  }

  @override
  String newId() => _store.newId(_movements);

  @override
  Stream<MovementsSnapshot> watch() => Stream.multi((controller) {
    StoreSnapshot? bank;
    StoreSnapshot? payments;
    bool bankFailed = false;
    bool paymentsFailed = false;
    void publish() {
      if (bank == null || payments == null || bankFailed || paymentsFailed) {
        return;
      }
      controller.add(
        MovementsSnapshot(
          fromCache: bank!.fromCache || payments!.fromCache,
          movements:
              [
                ...bank!.docs.map(_decode),
                for (final document in payments!.docs)
                  ...CardPaymentRecord.decode(document).expenses,
              ]..sort((a, b) {
                final date = b.date.compareTo(a.date);
                return date == 0 ? a.id.compareTo(b.id) : date;
              }),
        ),
      );
    }

    final bankSubscription = _store
        .watch(_movements)
        .listen(
          (snapshot) {
            bankFailed = false;
            bank = snapshot;
            publish();
          },
          onError: (Object error, StackTrace stack) {
            bankFailed = true;
            controller.addError(error, stack);
          },
        );
    final paymentsSubscription = _store
        .watch(FirebaseCardPaymentsRepository.collection)
        .listen(
          (snapshot) {
            paymentsFailed = false;
            payments = snapshot;
            publish();
          },
          onError: (Object error, StackTrace stack) {
            paymentsFailed = true;
            controller.addError(error, stack);
          },
        );
    controller.onCancel = () async {
      await bankSubscription.cancel();
      await paymentsSubscription.cancel();
    };
  });

  @override
  Future<void> save(Movement movement, {required bool creating}) async {
    final error = movement.validate();
    if (error != null) throw StateError(error);
    if (movement.cardPaymentId != null) {
      throw StateError('Anula el pago del crédito para corregir sus gastos.');
    }
    await _apply(movement.id, next: movement, creating: creating);
  }

  @override
  Future<void> delete(String id) => _apply(id);

  Future<void> _apply(
    String id, {
    Movement? next,
    bool creating = false,
  }) async {
    if (id.startsWith('payment:')) {
      throw StateError('Anula el pago del crédito para corregir sus gastos.');
    }
    // A server transaction reads the latest movement and all affected accounts
    // before writing. It cannot queue financial changes while offline.
    await _store.runTransaction((transaction) async {
      final reference = '$_movements/$id';
      final existing = await transaction.get(reference);
      final previous = existing.exists ? _decode(existing) : null;
      if (next == null && previous == null) return; // Delete retry.
      if (!creating && next != null && previous == null) {
        throw StateError('El movimiento ya no existe. Actualiza el historial.');
      }
      if (creating && previous != null) {
        if (_same(previous, next!)) return; // Same form submission retry.
        throw StateError('El movimiento ya existe. Actualiza el historial.');
      }
      final ids = {
        if (previous != null) previous.accountId,
        if (next != null) next.accountId,
      };
      final balances = <String, int>{};
      for (final accountId in ids) {
        final account = await transaction.get('$_accounts/$accountId');
        final data = account.data();
        if (data == null || data['archived'] != false) {
          throw StateError('La cuenta no existe o está archivada.');
        }
        balances[accountId] = Movement.adjustedBalance(
          data['balanceCents'] as int,
          previous: previous,
          next: next,
          accountId: accountId,
        );
      }
      for (final entry in balances.entries) {
        transaction.update('$_accounts/${entry.key}', {
          'balanceCents': entry.value,
          'lastMovementId': id,
          'balanceOperation': 'movement:$id',
          'updatedAt': ServerTimestamp.value,
        });
      }
      if (next == null) {
        transaction.delete(reference);
      } else {
        transaction.set(reference, {
          'accountId': next.accountId,
          'type': next.type.name,
          'amountCents': next.amountCents,
          'date': next.date,
          'category': next.category.name,
          'description': next.description,
          'createdAt': existing.data()?['createdAt'] ?? ServerTimestamp.value,
          'updatedAt': ServerTimestamp.value,
        });
      }
    });
  }

  static bool _same(Movement a, Movement b) =>
      a.accountId == b.accountId &&
      a.type == b.type &&
      a.amountCents == b.amountCents &&
      a.date == b.date &&
      a.category == b.category &&
      a.description == b.description;
}
