import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/accounts_repository.dart';
import 'package:monedario/data/repositories/catalogs_repository.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/data/repositories/transfers_repository.dart';
import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/transfer.dart';

import 'support/memory_document_store.dart';

const accountsPath = 'households/shared/accounts';
const movementsPath = 'households/shared/movements';
const transfersPath = 'households/shared/transfers';

Future<MemoryDocumentStore> seededStore() async {
  final store = MemoryDocumentStore();
  final accounts = FirestoreAccountsRepository(store);
  for (final id in ['a', 'b', 'c']) {
    await accounts.create(id, id.toUpperCase(), 10000, bank: Bank.pichincha);
  }
  return store;
}

Movement movement({
  String accountId = 'a',
  int cents = 1500,
  bool income = false,
}) => Movement(
  id: 'movement',
  accountId: accountId,
  type: income ? MovementType.income : MovementType.expense,
  amountCents: cents,
  date: DateTime(2026, 11, 10),
  category: income ? MovementCategory.salary : MovementCategory.groceries,
  description: '',
);

BankTransfer transfer({
  String source = 'a',
  String destination = 'b',
  int cents = 2500,
}) => BankTransfer(
  id: 'transfer',
  sourceId: source,
  destinationId: destination,
  amountCents: cents,
  date: DateTime(2026, 11, 10),
  description: '',
);

void main() {
  test('accounts map immutable snapshots, preserve IDs on retries and enforce archive rules', () async {
    final store = await seededStore();
    final repository = FirestoreAccountsRepository(store);
    await repository.create('a', 'A', 10000, bank: Bank.pichincha);
    expect(store.documents.length, 3);
    await expectLater(repository.archive('a'), throwsStateError);
    await expectLater(
      repository.rename('a', 'A', bank: Bank.guayaquil),
      throwsStateError,
    );
    await repository.rename('a', 'Ahorros');
    store.fromCache = true;
    final snapshot = await repository.watch().first;
    expect(snapshot.fromCache, isTrue);
    expect(snapshot.accounts.first.name, 'Ahorros');
    expect(snapshot.accounts.first.bank, Bank.pichincha);
    expect(() => snapshot.accounts.clear(), throwsUnsupportedError);
    store.documents['$accountsPath/a']!['balanceCents'] = 0;
    await repository.archive('a');
    expect(store.documents['$accountsPath/a']!['archived'], isTrue);
    await expectLater(repository.rename('a', 'Renombrada'), throwsStateError);
  });

  test('movement repository atomically reverses corrections and handles transaction and submission retries', () async {
    final store = await seededStore();
    final repository = FirestoreMovementsRepository(store);
    store.retryTransactionOnce = true;
    await repository.save(movement(), creating: true);
    await repository.save(movement(), creating: true);
    expect(store.documents['$accountsPath/a']!['balanceCents'], 8500);
    final corrected = movement(accountId: 'b', cents: 2025, income: true);
    await repository.save(corrected, creating: false);
    expect(store.documents['$accountsPath/a']!['balanceCents'], 10000);
    expect(store.documents['$accountsPath/b']!['balanceCents'], 12025);
    final snapshot = await repository.watch().first;
    expect(snapshot.movements.single.amountCents, 2025);
    expect(snapshot.movements.single.date, corrected.date);
    expect(snapshot.movements.single.category, MovementCategory.salary);
    expect(() => snapshot.movements.clear(), throwsUnsupportedError);
    await repository.delete('movement');
    await repository.delete('movement');
    expect(store.documents['$accountsPath/b']!['balanceCents'], 10000);
    expect(store.documents.containsKey('$movementsPath/movement'), isFalse);
  });

  test('failed movement commit and archived account leave every affected document unchanged', () async {
    final store = await seededStore();
    final repository = FirestoreMovementsRepository(store);
    store.commitFailure = const DataFailure('unavailable');
    await expectLater(
      repository.save(movement(), creating: true),
      throwsA(isA<DataFailure>()),
    );
    expect(store.documents['$accountsPath/a']!['balanceCents'], 10000);
    expect(store.documents.containsKey('$movementsPath/movement'), isFalse);
    await repository.save(movement(), creating: true);
    store.documents['$accountsPath/b']!['archived'] = true;
    await expectLater(
      repository.save(movement(accountId: 'b'), creating: false),
      throwsStateError,
    );
    expect(store.documents['$accountsPath/a']!['balanceCents'], 8500);
    expect(store.documents['$movementsPath/movement']!['accountId'], 'a');
  });

  test('transfer repository keeps both sides atomic through retries, endpoint correction and deletion', () async {
    final store = await seededStore();
    final repository = FirestoreTransfersRepository(store);
    store.retryTransactionOnce = true;
    await repository.save(transfer(), creating: true);
    await repository.save(transfer(), creating: true);
    expect(store.documents['$accountsPath/a']!['balanceCents'], 7500);
    expect(store.documents['$accountsPath/b']!['balanceCents'], 12500);
    store.commitFailure = const DataFailure('unavailable');
    await expectLater(
      repository.save(
        transfer(source: 'b', destination: 'c', cents: 3025),
        creating: false,
      ),
      throwsA(isA<DataFailure>()),
    );
    expect(store.documents['$accountsPath/a']!['balanceCents'], 7500);
    expect(store.documents['$accountsPath/b']!['balanceCents'], 12500);
    await repository.save(
      transfer(source: 'b', destination: 'c', cents: 3025),
      creating: false,
    );
    expect(store.documents['$accountsPath/a']!['balanceCents'], 10000);
    expect(store.documents['$accountsPath/b']!['balanceCents'], 6975);
    expect(store.documents['$accountsPath/c']!['balanceCents'], 13025);
    final snapshot = await repository.watch().first;
    expect(snapshot.transfers.single.sourceId, 'b');
    expect(snapshot.transfers.single.amountCents, 3025);
    await repository.delete('transfer');
    await repository.delete('transfer');
    expect(store.documents['$accountsPath/b']!['balanceCents'], 10000);
    expect(store.documents['$accountsPath/c']!['balanceCents'], 10000);
    expect(store.documents.containsKey('$transfersPath/transfer'), isFalse);
  });

  test('catalog initialization preserves customized inactive entries and merges offline defaults', () async {
    final store = MemoryDocumentStore();
    final repository = FirestoreCatalogsRepository(store);
    const category = MovementCategory(
      'groceries',
      'Supermercado',
      MovementType.expense,
      '🛒',
      active: false,
    );
    await repository.saveCategory(category);
    await repository.initialize();
    await repository.initialize();
    store.fromCache = true;
    final snapshot = await repository.watch().first;
    expect(snapshot.fromCache, isTrue);
    final saved = snapshot.categories.singleWhere(
      (entry) => entry.name == category.name,
    );
    expect(saved.label, 'Supermercado');
    expect(saved.active, isFalse);
    expect(snapshot.banks.length, Bank.values.length);
    expect(() => snapshot.categories.clear(), throwsUnsupportedError);
    expect(() => snapshot.banks.clear(), throwsUnsupportedError);
  });
}
