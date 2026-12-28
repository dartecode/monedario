import 'dart:async';

import 'support/memory_credit_cards.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_card_payments.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/data/repositories/accounts_repository.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';
import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/data/repositories/catalogs_repository.dart';
import 'package:monedario/ui/features/catalogs/views/catalogs_screen.dart';
import 'package:monedario/ui/features/catalogs/view_models/catalogs_view_model.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/movement_history.dart';
import 'package:monedario/ui/features/movements/views/movement_history.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/domain/models/transfer.dart';
import 'package:monedario/data/repositories/transfers_repository.dart';

const pets = MovementCategory('pets', 'Mascotas', MovementType.expense, '🐾');
const customBank = Bank('cooperative', 'Cooperativa del hogar');
const account = BankAccount(
  id: 'account',
  name: 'Ahorros',
  initialBalanceCents: 10000,
  balanceCents: 10000,
  archived: false,
  bank: customBank,
);

class MemoryCatalogs extends CatalogsRepository {
  final updates = StreamController<CatalogsSnapshot>.broadcast(sync: true);
  CatalogsSnapshot current = CatalogsSnapshot(
    banks: [...Bank.values, customBank],
    categories: [...MovementCategory.values, pets],
    fromCache: false,
  );
  int initializations = 0;
  int writes = 0;
  MovementCategory? savedCategory;
  Bank? savedBank;
  @override
  String newId() => 'new-entry';
  @override
  Stream<CatalogsSnapshot> watch() => Stream.multi((controller) {
    controller.add(current);
    final subscription = updates.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = subscription.cancel;
  });
  @override
  Future<void> initialize() async {
    initializations++;
  }

  @override
  Future<void> saveBank(Bank bank) async {
    writes++;
    savedBank = bank;
  }

  @override
  Future<void> saveCategory(MovementCategory category) async {
    writes++;
    savedCategory = category;
  }
}

class MemoryAccounts extends AccountsRepository {
  @override
  Stream<AccountsSnapshot> watch() =>
      Stream.value(AccountsSnapshot(accounts: [account], fromCache: false));
  @override
  String newId() => 'new-account';
  @override
  Future<void> archive(String id) async {}
  @override
  Future<void> create(
    String id,
    String name,
    int initialBalanceCents, {
    required Bank bank,
  }) async {}
  @override
  Future<void> rename(String id, String name, {Bank? bank}) async {}
}

class MemoryMovements extends MovementsRepository {
  @override
  Stream<MovementsSnapshot> watch() =>
      Stream.value(MovementsSnapshot(movements: [], fromCache: false));
  @override
  String newId() => 'new-movement';
  @override
  Future<void> delete(String id) async {}
  @override
  Future<void> save(Movement movement, {required bool creating}) async {}
}

class MemoryTransfers extends TransfersRepository {
  @override
  Stream<TransfersSnapshot> watch() =>
      Stream.value(TransfersSnapshot(transfers: [], fromCache: false));
  @override
  String newId() => 'new-transfer';
  @override
  Future<void> delete(String id) async {}
  @override
  Future<void> save(BankTransfer transfer, {required bool creating}) async {}
}

void mobileSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test(
    'catalogs preserve unknown IDs and only admin initializes or writes online',
    () async {
      expect(Bank.fromId('new-bank')?.id, 'new-bank');
      expect(Bank.fromId('new-bank')?.logoAsset, isNull);
      expect(
        MovementCategory.fromId('new-category', MovementType.expense).name,
        'new-category',
      );
      for (final role in UserRole.values) {
        final repository = MemoryCatalogs();
        final model = CatalogsViewModel(repository: repository, role: role);
        await Future<void>.delayed(Duration.zero);
        expect(repository.initializations, role == UserRole.admin ? 1 : 0);
        if (role == UserRole.viewer) {
          expect(await model.saveBank(customBank), isNotNull);
          expect(await model.saveCategory(pets), isNotNull);
        }
        repository.updates.add(
          CatalogsSnapshot(
            banks: [customBank],
            categories: [pets],
            fromCache: true,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(await model.saveBank(customBank), isNotNull);
        expect(repository.writes, 0);
        model.dispose();
        await repository.updates.close();
      }
    },
  );

  testWidgets(
    'home offers new movement from plus and administrator catalogs; viewer is read-only',
    (tester) async {
      mobileSize(tester);
      for (final role in UserRole.values) {
        final catalogs = MemoryCatalogs();
        await tester.pumpWidget(
          MaterialApp(
            home: AccountsScreen(
              key: ValueKey(role),
              role: role,
              profileFromCache: false,
              onSignOut: () {},
              accountsRepository: MemoryAccounts(),
              movementsRepository: MemoryMovements(),
              transfersRepository: MemoryTransfers(),
              creditCardsRepository: MemoryCreditCards(),
              cardPurchasesRepository: MemoryCardPurchases(),
              cardPaymentsRepository: MemoryCardPayments(),
              catalogsRepository: catalogs,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cuentas'));
        await tester.pumpAndSettle();
        expect(find.text(customBank.label), findsOneWidget);
        if (role == UserRole.admin) {
          await tester.tap(find.byTooltip('Registrar'));
          await tester.pumpAndSettle();
          expect(find.text('Nuevo movimiento'), findsOneWidget);
          await tester.tap(find.text('Nuevo movimiento'));
          await tester.pumpAndSettle();
          expect(find.text('Guardar movimiento'), findsOneWidget);
          await tester.tap(
            find.byType(DropdownButtonFormField<MovementCategory>),
          );
          await tester.pumpAndSettle();
          // The catalog is provided to the modal route as well as the home.
          expect(find.text('Mascotas'), findsWidgets);
          await tester.tap(find.text('Mascotas').last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Cancelar'));
          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Administración'));
          await tester.pumpAndSettle();
          expect(find.text('Agregar banco'), findsOneWidget);
          await tester.tap(find.text('Agregar banco'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nombre'),
            'Nuevo banco sin logo',
          );
          await tester.ensureVisible(find.text('Guardar'));
          await tester.tap(find.text('Guardar'));
          await tester.pumpAndSettle();
          expect(catalogs.savedBank?.label, 'Nuevo banco sin logo');
          expect(catalogs.savedBank?.logoAsset, isNull);
        } else {
          expect(find.byTooltip('Registrar'), findsNothing);
          expect(find.byTooltip('Administración'), findsNothing);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await catalogs.updates.close();
      }
    },
  );

  testWidgets('category editor saves emoji and deactivation with stable ID', (
    tester,
  ) async {
    mobileSize(tester);
    final repository = MemoryCatalogs();
    final model = CatalogsViewModel(
      repository: repository,
      role: UserRole.admin,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CatalogsScreen(
          model: model,
          onBack: () {},
          canManage: () => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Animales',
    );
    await tester.ensureVisible(find.text('🐾').last);
    await tester.tap(find.text('🐾').last);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.savedCategory?.name, 'new-entry');
    expect(repository.savedCategory?.label, 'Animales');
    expect(repository.savedCategory?.emoji, '🐾');
    expect(repository.savedCategory?.active, isFalse);
    expect(repository.savedCategory?.type, MovementType.expense);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
    await repository.updates.close();
  });

  testWidgets(
    'keyboard accepts composed emojis and rejects empty or multiple icons',
    (tester) async {
      mobileSize(tester);
      final repository = MemoryCatalogs();
      final model = CatalogsViewModel(
        repository: repository,
        role: UserRole.admin,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (_) => CatalogEntryForm(
                    model: model,
                    isBank: false,
                    canManage: () => true,
                    category: pets,
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      for (final emoji in ['👨‍👩‍👧‍👦', '👩🏽‍💻', '🇪🇨']) {
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        final field = find.widgetWithText(TextFormField, 'Emoji o símbolo');
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        final input = tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        expect(input.controller.selection.start, 0);
        expect(input.controller.selection.end, pets.emoji.length);
        if (repository.writes == 0) {
          for (final invalid in ['', '🐾🐶']) {
            await tester.enterText(field, invalid);
            await tester.ensureVisible(find.text('Guardar'));
            await tester.tap(find.text('Guardar'));
            await tester.pumpAndSettle();
            expect(
              find.text('Escribe o elige un solo emoji o símbolo.'),
              findsOneWidget,
            );
            expect(repository.writes, 0);
          }
        }
        await tester.enterText(field, emoji);
        await tester.ensureVisible(find.text('Guardar'));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(repository.savedCategory?.name, pets.name);
        expect(repository.savedCategory?.emoji, emoji);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  testWidgets(
    'expanded emoji groups update the keyboard field and persist selection',
    (tester) async {
      mobileSize(tester);
      final repository = MemoryCatalogs();
      final model = CatalogsViewModel(
        repository: repository,
        role: UserRole.admin,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (_) => CatalogEntryForm(
                    model: model,
                    isBank: false,
                    canManage: () => true,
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
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre'),
        'Verduras',
      );
      await tester.ensureVisible(find.text('Comida y bebida'));
      await tester.tap(find.text('Comida y bebida'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('🥑'));
      await tester.tap(find.text('🥑'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextFormField, 'Emoji o símbolo');
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: field, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        '🥑',
      );
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.savedCategory?.emoji, '🥑');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  testWidgets(
    'history groups by day with exact net totals and category emoji',
    (tester) async {
      mobileSize(tester);
      final entries = [
        Movement(
          id: 'old',
          accountId: 'account',
          type: MovementType.expense,
          amountCents: 100,
          date: DateTime(2026, 11, 8),
          category: MovementCategory.atm,
          description: 'Cajero',
        ),
        Movement(
          id: 'expense',
          accountId: 'account',
          type: MovementType.expense,
          amountCents: 1700,
          date: DateTime(2026, 11, 10, 8),
          category: pets,
          description: 'Alimento para mascotas',
        ),
        Movement(
          id: 'income',
          accountId: 'account',
          type: MovementType.income,
          amountCents: 10000,
          date: DateTime(2026, 11, 10, 20),
          category: MovementCategory.salary,
          description: 'Nómina',
        ),
      ];
      final groups = MovementDayGroup.group(entries);
      expect(groups.length, 2);
      expect(groups.first.netCents, 8300);
      expect(groups.last.netCents, -100);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MovementHistory(
                groups: groups,
                accounts: const [account],
                canWrite: false,
                onEdit: (_) {},
                onDelete: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('10 nov 2026'), findsOneWidget);
      expect(find.text('+\$83.00 USD'), findsOneWidget);
      expect(find.text('-\$17.00'), findsOneWidget);
      expect(find.text('🐾'), findsOneWidget);
      expect(find.byTooltip('Opciones del movimiento'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
