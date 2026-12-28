import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/movement_history.dart';
import 'package:monedario/ui/features/movements/views/movement_history.dart';
import 'package:monedario/domain/models/transfer.dart';
import 'package:monedario/ui/features/transfers/views/transfer_form.dart';
import 'package:monedario/data/repositories/transfers_repository.dart';
import 'package:monedario/ui/features/transfers/view_models/transfers_view_model.dart';

class MemoryTransfersRepository implements TransfersRepository {
  final updates = StreamController<TransfersSnapshot>.broadcast(sync: true);
  int writes = 0;
  int allocatedIds = 0;
  BankTransfer? saved;
  Object? failure;
  Completer<void>? pending;
  @override
  Stream<TransfersSnapshot> watch() => updates.stream;
  @override
  String newId() => 'transfer-${++allocatedIds}';
  @override
  Future<void> save(BankTransfer transfer, {required bool creating}) async {
    writes++;
    if (failure != null) throw failure!;
    if (pending != null) await pending!.future;
    saved = transfer;
  }

  @override
  Future<void> delete(String id) async {
    writes++;
    if (failure != null) throw failure!;
  }
}

BankTransfer sample({
  String source = 'a',
  String destination = 'b',
  int cents = 5000,
}) => BankTransfer(
  id: 'transfer',
  sourceId: source,
  destinationId: destination,
  amountCents: cents,
  date: DateTime(2026, 11, 10),
  description: 'Entre cuentas',
);
const accounts = [
  BankAccount(
    id: 'a',
    name: 'Ahorros',
    initialBalanceCents: 50000,
    balanceCents: 50000,
    archived: false,
  ),
  BankAccount(
    id: 'b',
    name: 'Corriente',
    initialBalanceCents: 20000,
    balanceCents: 20000,
    archived: false,
  ),
];

void main() {
  test('exact cents, reversal, direction and four-account corrections preserve total funds', () {
    final first = sample();
    expect(first.validate(), isNull);
    expect(first.effectOn('a'), -5000);
    expect(first.effectOn('b'), 5000);
    expect(first.effectOn('other'), 0);
    expect(
      BankTransfer.adjustedBalance(50000, accountId: 'a', next: first),
      45000,
    );
    expect(
      BankTransfer.adjustedBalance(20000, accountId: 'b', next: first),
      25000,
    );
    final correction = sample(cents: 7501);
    expect(
      BankTransfer.adjustedBalance(
        45000,
        accountId: 'a',
        previous: first,
        next: correction,
      ),
      42499,
    );
    expect(
      BankTransfer.adjustedBalance(
        25000,
        accountId: 'b',
        previous: first,
        next: correction,
      ),
      27501,
    );
    final reversed = sample(source: 'b', destination: 'a', cents: 2000);
    expect(
      BankTransfer.adjustedBalance(
        42499,
        accountId: 'a',
        previous: correction,
        next: reversed,
      ),
      52000,
    );
    expect(
      BankTransfer.adjustedBalance(
        27501,
        accountId: 'b',
        previous: correction,
        next: reversed,
      ),
      18000,
    );
    final moved = sample(source: 'c', destination: 'd', cents: 3000);
    final originalBalances = {'a': 45000, 'b': 25000, 'c': 10000, 'd': 7000};
    final adjusted = {
      for (final entry in originalBalances.entries)
        entry.key: BankTransfer.adjustedBalance(
          entry.value,
          accountId: entry.key,
          previous: first,
          next: moved,
        ),
    };
    expect(adjusted, {'a': 50000, 'b': 20000, 'c': 7000, 'd': 10000});
    expect(adjusted.values.reduce((a, b) => a + b), 87000);
    expect(
      BankTransfer.adjustedBalance(45000, accountId: 'a', previous: first),
      50000,
    );
    expect(
      BankTransfer.adjustedBalance(25000, accountId: 'b', previous: first),
      20000,
    );
    expect(sample(destination: 'a').validate(), isNotNull);
    expect(sample(cents: 0).validate(), isNotNull);
    expect(sample(cents: -1).validate(), isNotNull);
    expect(
      () => BankTransfer.adjustedBalance(
        Usd.maxCents,
        accountId: 'b',
        next: first,
      ),
      throwsStateError,
    );
  });

  test('viewer, cache, in-flight submissions and failures cannot invent confirmed transfers', () async {
    for (final role in UserRole.values) {
      final repository = MemoryTransfersRepository();
      final model = TransfersViewModel(repository: repository, role: role);
      repository.updates.add(TransfersSnapshot(transfers: [], fromCache: true));
      expect(await model.save(sample(), creating: true), isNotNull);
      expect(await model.delete('transfer'), isNotNull);
      expect(repository.writes, 0);
      repository.updates.add(
        TransfersSnapshot(transfers: [sample()], fromCache: false),
      );
      if (role == UserRole.admin) {
        expect(
          await model.save(sample(destination: 'a'), creating: true),
          isNotNull,
        );
        expect(repository.writes, 0);
        repository.pending = Completer<void>();
        final first = model.save(sample(), creating: true);
        expect(model.busy, isTrue);
        expect(await model.save(sample(), creating: true), isNotNull);
        expect(repository.writes, 1);
        repository.pending!.complete();
        expect(await first, isNull);
        repository.failure = StateError('Una cuenta está archivada.');
        expect(await model.delete('transfer'), 'Una cuenta está archivada.');
        expect(model.transfers.length, 1);
        expect(model.busy, isFalse);
      } else {
        expect(await model.save(sample(), creating: false), isNotNull);
        expect(await model.delete('transfer'), isNotNull);
        expect(repository.writes, 0);
      }
      repository.updates.addError(StateError('Sin acceso'));
      expect(model.canWrite, isFalse);
      model.dispose();
      await repository.updates.close();
    }
  });

  testWidgets(
    'form validates different accounts and point decimals and reuses its ID after failure',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryTransfersRepository();
      final model = TransfersViewModel(
        repository: repository,
        role: UserRole.admin,
      );
      repository.updates.add(
        TransfersSnapshot(transfers: [], fromCache: false),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => TransferForm(
                    model: model,
                    accounts: accounts,
                    canWrite: () => true,
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final amount = find.widgetWithText(TextFormField, 'Importe en USD');
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: amount, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        isEmpty,
      );
      await tester.ensureVisible(find.text('Guardar transferencia'));
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      expect(find.text('Selecciona la cuenta de origen.'), findsOneWidget);
      expect(find.text('Selecciona la cuenta de destino.'), findsOneWidget);
      Future<void> select(String label, String value) async {
        final field = find.widgetWithText(
          DropdownButtonFormField<String>,
          label,
        );
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text(value).last);
        await tester.pumpAndSettle();
      }

      await select('Cuenta de origen', 'Ahorros');
      await select('Cuenta de destino', 'Ahorros');
      await tester.enterText(amount, '50,25');
      await tester.ensureVisible(find.text('Guardar transferencia'));
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      expect(
        find.text('El destino debe ser diferente del origen.'),
        findsOneWidget,
      );
      expect(repository.writes, 0);
      await select('Cuenta de destino', 'Corriente');
      await tester.enterText(amount, '50.25');
      repository.failure = StateError('Sin confirmar');
      await tester.ensureVisible(find.text('Guardar transferencia'));
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      expect(find.text('Sin confirmar'), findsOneWidget);
      expect(repository.allocatedIds, 1);
      repository.failure = null;
      await tester.ensureVisible(find.text('Guardar transferencia'));
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      expect(repository.saved?.id, 'transfer-1');
      expect(repository.saved?.sourceId, 'a');
      expect(repository.saved?.destinationId, 'b');
      expect(repository.saved?.amountCents, 5025);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  testWidgets(
    'history shows each transfer once, keeps income/expense totals and applies account signs',
    (tester) async {
      final transfer = sample();
      final movement = Movement(
        id: 'income',
        accountId: 'a',
        type: MovementType.income,
        amountCents: 10000,
        date: transfer.date,
        category: MovementCategory.salary,
        description: 'Sueldo',
      );
      expect(
        MovementDayGroup.group(
          [movement],
          transfers: [transfer],
        ).single.netCents,
        10000,
      );
      expect(
        MovementDayGroup.group([], transfers: [transfer]).single.netCents,
        0,
      );
      for (final accountId in [null, 'a', 'b']) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MovementHistory(
                  groups: MovementDayGroup.group(
                    [movement],
                    transfers: [transfer],
                  ),
                  accounts: accounts,
                  canWrite: false,
                  accountId: accountId,
                  onEdit: (_) {},
                  onDelete: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Transferencia'), findsOneWidget);
        expect(find.text('De: Ahorros'), findsOneWidget);
        expect(find.text('A: Corriente'), findsOneWidget);
        expect(find.text('+\$100.00 USD'), findsOneWidget);
        expect(find.text('Ingresos − gastos'), findsOneWidget);
        expect(
          find.text(
            '${accountId == 'a'
                ? '-'
                : accountId == 'b'
                ? '+'
                : '↔ '}\$50.00',
          ),
          findsOneWidget,
        );
        expect(find.byTooltip('Opciones de la transferencia'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
