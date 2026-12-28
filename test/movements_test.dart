import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/ui/features/movements/views/movement_form.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/ui/features/movements/view_models/movements_view_model.dart';

class MemoryMovementsRepository implements MovementsRepository {
  final updates = StreamController<MovementsSnapshot>.broadcast(sync: true);
  int writes = 0;
  Movement? saved;
  Object? failure;
  Completer<void>? pending;

  @override
  Stream<MovementsSnapshot> watch() => updates.stream;
  @override
  String newId() => 'new-movement';
  @override
  Future<void> save(Movement movement, {required bool creating}) async {
    writes++;
    if (failure != null) throw failure!;
    if (pending != null) await pending!.future;
    saved = movement;
  }

  @override
  Future<void> delete(String id) async {
    writes++;
    if (failure != null) throw failure!;
  }
}

Movement sample({
  String account = 'bank-a',
  int cents = 10000,
  MovementType type = MovementType.income,
  MovementCategory? category,
}) => Movement(
  id: 'movement',
  accountId: account,
  amountCents: cents,
  type: type,
  date: DateTime(2026, 11, 10),
  category:
      category ??
      (type == MovementType.income
          ? MovementCategory.salary
          : MovementCategory.groceries),
  description: '',
);

void main() {
  test('creation, correction, type change, account change and deletion reverse exact cents', () {
    final income = sample();
    final expense = sample(cents: 4025, type: MovementType.expense);
    expect(
      Movement.adjustedBalance(50000, next: income, accountId: 'bank-a'),
      60000,
    );
    expect(
      Movement.adjustedBalance(50000, next: expense, accountId: 'bank-a'),
      45975,
    );
    expect(
      Movement.adjustedBalance(
        60000,
        previous: income,
        next: sample(cents: 15001),
        accountId: 'bank-a',
      ),
      65001,
    );
    expect(
      Movement.adjustedBalance(
        60000,
        previous: income,
        next: expense,
        accountId: 'bank-a',
      ),
      45975,
    );
    final moved = sample(account: 'bank-b');
    expect(
      Movement.adjustedBalance(
        60000,
        previous: income,
        next: moved,
        accountId: 'bank-a',
      ),
      50000,
    );
    expect(
      Movement.adjustedBalance(
        20000,
        previous: income,
        next: moved,
        accountId: 'bank-b',
      ),
      30000,
    );
    expect(
      Movement.adjustedBalance(45975, previous: expense, accountId: 'bank-a'),
      50000,
    );
    expect(
      () => Movement.adjustedBalance(
        Usd.maxCents,
        next: income,
        accountId: 'bank-a',
      ),
      throwsStateError,
    );
    expect(sample(cents: 0).validate(), isNotNull);
    expect(sample(cents: -1).validate(), isNotNull);
    expect(sample(category: MovementCategory.atm).validate(), isNotNull);
    expect(
      sample(
        type: MovementType.expense,
        category: MovementCategory.atm,
      ).validate(),
      isNull,
    );
  });

  test(
    'viewer, offline cache and failed synchronization never write',
    () async {
      for (final role in UserRole.values) {
        final repository = MemoryMovementsRepository();
        final model = MovementsViewModel(repository: repository, role: role);
        repository.updates.add(
          MovementsSnapshot(movements: [], fromCache: true),
        );
        expect(await model.save(sample(), creating: true), isNotNull);
        expect(await model.delete('movement'), isNotNull);
        expect(repository.writes, 0);
        repository.updates.add(
          MovementsSnapshot(movements: [], fromCache: false),
        );
        expect(model.canWrite, role == UserRole.admin);
        if (role == UserRole.viewer) {
          expect(await model.save(sample(), creating: false), isNotNull);
          expect(repository.writes, 0);
        }
        repository.updates.addError(StateError('Sin acceso'));
        expect(model.canWrite, isFalse);
        expect(model.error, isNotNull);
        model.dispose();
        await repository.updates.close();
      }
    },
  );

  test('busy state prevents double submission; failures preserve confirmed history', () async {
    final repository = MemoryMovementsRepository();
    final model = MovementsViewModel(
      repository: repository,
      role: UserRole.admin,
    );
    repository.updates.add(
      MovementsSnapshot(movements: [sample()], fromCache: false),
    );
    repository.pending = Completer<void>();
    final saving = model.save(sample(), creating: false);
    expect(model.busy, isTrue);
    expect(await model.save(sample(), creating: false), isNotNull);
    expect(repository.writes, 1);
    repository.pending!.complete();
    expect(await saving, isNull);
    repository.failure = StateError('La cuenta está archivada.');
    expect(await model.delete('movement'), 'La cuenta está archivada.');
    expect(model.movements.length, 1);
    expect(model.busy, isFalse);
    model.dispose();
    await repository.updates.close();
  });

  testWidgets(
    'form validates amount/category, resets category when type changes and submits selected data',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryMovementsRepository();
      final model = MovementsViewModel(
        repository: repository,
        role: UserRole.admin,
      );
      repository.updates.add(
        MovementsSnapshot(movements: [], fromCache: false),
      );
      const account = BankAccount(
        id: 'bank-a',
        name: 'Ahorros',
        initialBalanceCents: 50000,
        balanceCents: 50000,
        archived: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => MovementForm(
                    model: model,
                    accounts: const [account],
                    initialAccountId: 'bank-a',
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
      await tester.ensureVisible(find.text('Guardar movimiento'));
      await tester.tap(find.text('Guardar movimiento'));
      await tester.pumpAndSettle();
      expect(find.text('Selecciona una categoría.'), findsOneWidget);
      expect(repository.writes, 0);
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<MovementCategory>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<MovementCategory>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alimentación').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ingreso'));
      await tester.tap(find.text('Ingreso'));
      await tester.pumpAndSettle();
      expect(find.text('Alimentación'), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<MovementCategory>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sueldo').last);
      await tester.pumpAndSettle();
      await tester.enterText(amount, '100,25');
      await tester.ensureVisible(find.text('Guardar movimiento'));
      await tester.tap(find.text('Guardar movimiento'));
      await tester.pumpAndSettle();
      expect(repository.writes, 0);
      await tester.enterText(amount, '100.25');
      await tester.ensureVisible(find.text('Guardar movimiento'));
      await tester.tap(find.text('Guardar movimiento'));
      await tester.pumpAndSettle();
      expect(repository.saved?.amountCents, 10025);
      expect(repository.saved?.type, MovementType.income);
      expect(repository.saved?.category, MovementCategory.salary);
      expect(repository.saved?.accountId, 'bank-a');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );
}
