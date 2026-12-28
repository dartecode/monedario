import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/data/repositories/accounts_repository.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';
import 'package:monedario/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/access_policy.dart';

class MemoryAccountsRepository implements AccountsRepository {
  final updates = StreamController<AccountsSnapshot>.broadcast(sync: true);
  int writes = 0;
  Object? failure;
  Bank? savedBank;
  int? savedCents;

  @override
  Stream<AccountsSnapshot> watch() => updates.stream;
  @override
  String newId() => 'new-account';
  @override
  Future<void> create(
    String id,
    String name,
    int initialBalanceCents, {
    required Bank bank,
  }) async {
    writes++;
    if (failure != null) throw failure!;
    savedBank = bank;
    savedCents = initialBalanceCents;
  }

  @override
  Future<void> rename(String id, String name, {Bank? bank}) =>
      create(id, name, 0, bank: bank ?? Bank.pichincha);
  @override
  Future<void> archive(String id) => create(id, '', 0, bank: Bank.pichincha);
}

void main() {
  testWidgets(
    'account form starts empty and requires bank and point-decimal balance',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryAccountsRepository();
      final model = AccountsViewModel(
        repository: repository,
        role: UserRole.admin,
      );
      repository.updates.add(AccountsSnapshot(accounts: [], fromCache: false));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AccountForm(model: model),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final balance = find.widgetWithText(
        TextFormField,
        'Saldo inicial en USD',
      );
      final balanceInput = find.descendant(
        of: balance,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(balanceInput).controller.text,
        isEmpty,
      );
      expect(find.text('0.00'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre de la cuenta'),
        'Ahorros',
      );
      await tester.tap(find.text('Guardar cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Selecciona el banco de la cuenta.'), findsOneWidget);
      expect(
        find.text('Ingresa el saldo inicial; escribe 0 si no tiene fondos.'),
        findsOneWidget,
      );
      expect(repository.writes, 0);
      await tester.tap(find.byType(DropdownButtonFormField<Bank>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banco Guayaquil').last);
      await tester.pumpAndSettle();
      await tester.enterText(balance, '500,25');
      await tester.ensureVisible(find.text('Guardar cuenta'));
      await tester.tap(find.text('Guardar cuenta'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Usa solo punto decimal y hasta 2 decimales, sin separadores de miles.',
        ),
        findsOneWidget,
      );
      expect(repository.writes, 0);
      await tester.enterText(balance, '500.25');
      await tester.ensureVisible(find.text('Guardar cuenta'));
      await tester.tap(find.text('Guardar cuenta'));
      await tester.pumpAndSettle();
      expect(repository.savedBank, Bank.guayaquil);
      expect(repository.savedCents, 50025);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  test('USD parsing preserves cents, accepts only decimal points and rejects rounding', () {
    expect(Usd.parse('500.25'), 50025);
    expect(Usd.parse('0.01'), 1);
    expect(Usd.parse('-12.3'), -1230);
    expect(Usd.parse(' 10 '), 1000);
    expect(Usd.parse('9999999999.99'), Usd.maxCents);
    for (final invalid in [
      '',
      '1.001',
      '1,000.00',
      '500,25',
      '1,000',
      '1e3',
      'NaN',
      '10000000000',
    ]) {
      expect(Usd.parse(invalid), isNull, reason: invalid);
    }
    expect(Usd.format(-1230), '-\$12.30');
    expect(Usd.format(1), '\$0.01');
  });

  test(
    'viewer and cached sessions cannot reach the write repository',
    () async {
      for (final role in UserRole.values) {
        final repository = MemoryAccountsRepository();
        final model = AccountsViewModel(repository: repository, role: role);
        repository.updates.add(AccountsSnapshot(accounts: [], fromCache: true));
        expect(
          await model.create('id', 'Banco', 100, bank: Bank.pichincha),
          isNotNull,
        );
        expect(await model.rename('id', 'Banco'), isNotNull);
        expect(await model.archive('id'), isNotNull);
        expect(repository.writes, 0);
        repository.updates.add(
          AccountsSnapshot(accounts: [], fromCache: false),
        );
        expect(model.canWrite, role == UserRole.admin);
        if (role == UserRole.viewer) {
          expect(
            await model.create('id', 'Banco', 100, bank: Bank.pichincha),
            isNotNull,
          );
          expect(repository.writes, 0);
        }
        model.dispose();
        await repository.updates.close();
      }
    },
  );

  test('total excludes archived accounts; failed saves do not invent confirmed accounts', () async {
    final repository = MemoryAccountsRepository();
    final model = AccountsViewModel(
      repository: repository,
      role: UserRole.admin,
    );
    repository.updates.add(
      AccountsSnapshot(
        accounts: [
          const BankAccount(
            id: '1',
            name: 'Uno',
            initialBalanceCents: 50025,
            balanceCents: 50025,
            archived: false,
          ),
          const BankAccount(
            id: '2',
            name: 'Dos',
            initialBalanceCents: -100,
            balanceCents: -100,
            archived: false,
          ),
          const BankAccount(
            id: '3',
            name: 'Tres',
            initialBalanceCents: 0,
            balanceCents: 0,
            archived: true,
          ),
        ],
        fromCache: false,
      ),
    );
    expect(model.totalCents, 49925);
    expect(model.active.length, 2);
    expect(model.archived.length, 1);
    expect(model.lastServerUpdate, isNotNull);
    repository.failure = StateError('Fallo de prueba');
    expect(
      await model.create('4', 'Cuatro', 100, bank: Bank.pichincha),
      'Fallo de prueba',
    );
    expect(model.accounts.length, 3);
    expect(model.busy, isFalse);
    repository.updates.addError(StateError('Sin acceso'));
    expect(model.canWrite, isFalse);
    expect(model.error, isNotNull);
    model.dispose();
    await repository.updates.close();
  });
}
