import '../../domain/models/transfer.dart';
import '../services/document_store.dart';

abstract class TransfersRepository {
  Stream<TransfersSnapshot> watch();
  String newId();
  Future<void> save(BankTransfer transfer, {required bool creating});
  Future<void> delete(String id);
}

class FirestoreTransfersRepository implements TransfersRepository {
  FirestoreTransfersRepository(this._store);
  final DocumentStore _store;
  static const _transfers = 'households/shared/transfers';
  static const _accounts = 'households/shared/accounts';

  static BankTransfer _decode(StoreDocument document) {
    final data = document.data()!;
    return BankTransfer(
      id: document.id,
      sourceId: data['sourceId'] as String,
      destinationId: data['destinationId'] as String,
      amountCents: data['amountCents'] as int,
      date: data['date'] as DateTime,
      description: data['description'] as String,
    );
  }

  @override
  String newId() => _store.newId(_transfers);
  @override
  Stream<TransfersSnapshot> watch() => _store
      .watch(_transfers)
      .map(
        (snapshot) => TransfersSnapshot(
          fromCache: snapshot.fromCache,
          transfers: snapshot.docs.map(_decode).toList()
            ..sort((a, b) {
              final date = b.date.compareTo(a.date);
              return date == 0 ? a.id.compareTo(b.id) : date;
            }),
        ),
      );

  @override
  Future<void> save(BankTransfer transfer, {required bool creating}) async {
    final error = transfer.validate();
    if (error != null) throw StateError(error);
    await _apply(transfer.id, next: transfer, creating: creating);
  }

  @override
  Future<void> delete(String id) => _apply(id);

  Future<void> _apply(
    String id, {
    BankTransfer? next,
    bool creating = false,
  }) async {
    // All reads precede all writes. Up to four accounts can be affected when
    // correcting both endpoints; retries always recalculate current balances.
    await _store.runTransaction((transaction) async {
      final reference = '$_transfers/$id';
      final existing = await transaction.get(reference);
      final previous = existing.exists ? _decode(existing) : null;
      if (next == null && previous == null) return;
      if (next != null && !creating && previous == null) {
        throw StateError(
          'La transferencia ya no existe. Actualiza el historial.',
        );
      }
      if (creating && previous != null) {
        if (_same(previous, next!)) return;
        throw StateError('La transferencia ya existe. Actualiza el historial.');
      }
      final ids = {
        if (previous != null) ...[previous.sourceId, previous.destinationId],
        if (next != null) ...[next.sourceId, next.destinationId],
      };
      final balances = <String, int>{};
      for (final accountId in ids) {
        final account = await transaction.get('$_accounts/$accountId');
        final data = account.data();
        if (data == null || data['archived'] != false) {
          throw StateError('Una de las cuentas no existe o está archivada.');
        }
        balances[accountId] = BankTransfer.adjustedBalance(
          data['balanceCents'] as int,
          accountId: accountId,
          previous: previous,
          next: next,
        );
      }
      for (final balance in balances.entries) {
        transaction.update('$_accounts/${balance.key}', {
          'balanceCents': balance.value,
          'lastTransferId': id,
          'balanceOperation': 'transfer:$id',
          'updatedAt': ServerTimestamp.value,
        });
      }
      if (next == null) {
        transaction.delete(reference);
      } else {
        transaction.set(reference, {
          'sourceId': next.sourceId,
          'destinationId': next.destinationId,
          'amountCents': next.amountCents,
          'date': next.date,
          'description': next.description,
          'createdAt': existing.data()?['createdAt'] ?? ServerTimestamp.value,
          'updatedAt': ServerTimestamp.value,
        });
      }
    });
  }

  static bool _same(BankTransfer a, BankTransfer b) =>
      a.sourceId == b.sourceId &&
      a.destinationId == b.destinationId &&
      a.amountCents == b.amountCents &&
      a.date.isAtSameMomentAs(b.date) &&
      a.description == b.description;
}
