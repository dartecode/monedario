import '../../domain/models/account.dart';
import '../../domain/models/bank.dart';
import '../models/account_record.dart';
import '../services/document_store.dart';

abstract class AccountsRepository {
  Stream<AccountsSnapshot> watch();
  String newId();
  Future<void> create(
    String id,
    String name,
    int initialBalanceCents, {
    required Bank bank,
  });
  Future<void> rename(String id, String name, {Bank? bank});
  Future<void> archive(String id);
}

class FirestoreAccountsRepository implements AccountsRepository {
  FirestoreAccountsRepository(this._store);
  final DocumentStore _store;

  static const _accounts = 'households/shared/accounts';

  @override
  String newId() => _store.newId(_accounts);

  @override
  Stream<AccountsSnapshot> watch() => _store
      .watch(_accounts)
      .map(
        (snapshot) => AccountsSnapshot(
          accounts:
              snapshot.docs
                  .map((doc) => AccountRecord.decode(doc.id, doc.data()!))
                  .toList()
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                ),
          fromCache: snapshot.fromCache,
        ),
      );

  @override
  Future<void> create(
    String id,
    String name,
    int initialBalanceCents, {
    required Bank bank,
  }) async {
    final normalized = name.trim();
    if (normalized.isEmpty ||
        normalized.length > 60 ||
        initialBalanceCents.abs() > Usd.maxCents) {
      throw StateError('Datos de cuenta inválidos.');
    }
    // Transactions require the server: financial writes are never queued offline.
    // The form retains this ID so a retry cannot create a second account.
    await _store.runTransaction((transaction) async {
      final reference = '$_accounts/$id';
      final existing = await transaction.get(reference);
      if (existing.exists) {
        final data = existing.data()!;
        if (data['name'] == normalized &&
            data['bankId'] == bank.id &&
            data['initialBalanceCents'] == initialBalanceCents) {
          return;
        }
        throw StateError('La cuenta ya existe. Actualiza la lista.');
      }
      transaction.set(reference, {
        'name': normalized,
        'bankId': bank.id,
        'currency': 'USD',
        'initialBalanceCents': initialBalanceCents,
        'balanceCents': initialBalanceCents,
        'archived': false,
        'createdAt': ServerTimestamp.value,
        'updatedAt': ServerTimestamp.value,
      });
    });
  }

  @override
  Future<void> rename(String id, String name, {Bank? bank}) async {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 60) {
      throw StateError('Escribe un nombre de hasta 60 caracteres.');
    }
    await _change(id, (account) {
      if (account.archived) throw StateError('La cuenta está archivada.');
      if (bank != null && account.bank != null && bank != account.bank) {
        throw StateError(
          'No se puede cambiar el banco de una cuenta existente.',
        );
      }
      return {'name': normalized, if (bank != null) 'bankId': bank.id};
    });
  }

  @override
  Future<void> archive(String id) => _change(id, (account) {
    if (account.balanceCents != 0) {
      throw StateError('Solo puedes archivar cuentas con saldo cero.');
    }
    return {'archived': true};
  });

  Future<void> _change(
    String id,
    Map<String, dynamic> Function(BankAccount) changes,
  ) async {
    await _store.runTransaction((transaction) async {
      final reference = '$_accounts/$id';
      final document = await transaction.get(reference);
      if (!document.exists) throw StateError('La cuenta ya no existe.');
      transaction.update(reference, {
        ...changes(AccountRecord.decode(id, document.data()!)),
        'updatedAt': ServerTimestamp.value,
      });
    });
  }
}
