import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/use_cases/credit_card_calendar.dart';
import 'package:monedario/ui/core/theme.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';
import 'package:monedario/ui/features/credit_cards/view_models/credit_cards_view_model.dart';
import 'package:monedario/ui/features/credit_cards/views/credit_cards_screen.dart';

import 'catalogs_test.dart'
    show MemoryAccounts, MemoryCatalogs, MemoryMovements, MemoryTransfers;
import 'support/memory_credit_cards.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_card_payments.dart';
import 'support/memory_document_store.dart';

const settings = CreditCardSettings(
  name: 'Visa del hogar',
  closingDay: 15,
  dueDay: 5,
);
const card = CreditCard(id: 'visa', settings: settings);
Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('settings validate names and days; archive requires zero debt and no pending installments', () {
    expect(settings.validate(), isNull);
    for (final day in [0, -1, 32]) {
      expect(
        CreditCardSettings(name: 'Visa', closingDay: day, dueDay: 1).validate(),
        isNotNull,
      );
      expect(
        CreditCardSettings(name: 'Visa', closingDay: 1, dueDay: day).validate(),
        isNotNull,
      );
    }
    expect(
      const CreditCardSettings(
        name: '   ',
        closingDay: 1,
        dueDay: 31,
      ).validate(),
      isNotNull,
    );
    expect(
      CreditCardSettings(name: 'a' * 61, closingDay: 1, dueDay: 31).validate(),
      isNotNull,
    );
    expect(card.canArchive, isTrue);
    expect(
      const CreditCard(id: 'visa', settings: settings, debtCents: 1).canArchive,
      isFalse,
    );
    expect(
      const CreditCard(
        id: 'visa',
        settings: settings,
        pendingInstallments: 1,
      ).canArchive,
      isFalse,
    );
    expect(
      const CreditCard(
        id: 'visa',
        settings: settings,
        archived: true,
      ).canArchive,
      isFalse,
    );
  });

  test('calendar clamps month ends, respects leap years, includes today and rolls into the next year', () {
    const calendar = CreditCardCalendar();
    for (final year in [2024, 2026]) {
      final cycle = calendar.nextCycle(
        const CreditCardSettings(name: 'Visa', closingDay: 31, dueDay: 5),
        DateTime(year, 2, 10),
      );
      expect(cycle.closingDate, DateTime(year, 2, year == 2024 ? 29 : 28));
      expect(cycle.dueDate, DateTime(year, 3, 5));
    }
    final today = calendar.nextCycle(settings, DateTime(2026, 11, 15, 23, 59));
    expect(today.closingDate, DateTime(2026, 11, 15));
    expect(today.dueDate, DateTime(2026, 12, 5));
    final passed = calendar.nextCycle(settings, DateTime(2026, 12, 16));
    expect(passed.closingDate, DateTime(2027, 1, 15));
    expect(passed.dueDate, DateTime(2027, 2, 5));
    final sameMonth = calendar.nextCycle(
      const CreditCardSettings(name: 'Visa', closingDay: 5, dueDay: 20),
      DateTime(2026, 11, 1),
    );
    expect(sameMonth.dueDate, DateTime(2026, 11, 20));
    final equal = calendar.nextCycle(
      const CreditCardSettings(name: 'Visa', closingDay: 31, dueDay: 31),
      DateTime(2026, 1, 1),
    );
    expect(equal.dueDate, DateTime(2026, 2, 28));
    final clampedEqual = calendar.nextCycle(
      const CreditCardSettings(name: 'Visa', closingDay: 28, dueDay: 30),
      DateTime(2026, 2, 1),
    );
    expect(clampedEqual.dueDate, DateTime(2026, 3, 30));
  });

  test('repository is idempotent, maps immutable snapshots and never changes bank balances', () async {
    final store = MemoryDocumentStore();
    store.documents['households/shared/accounts/bank'] = {
      'balanceCents': 12345,
    };
    final repository = FirestoreCreditCardsRepository(store);
    store.retryTransactionOnce = true;
    await repository.create('visa', settings);
    await repository.create('visa', settings);
    expect(store.documents.length, 2);
    expect(
      store.documents['households/shared/accounts/bank']!['balanceCents'],
      12345,
    );
    final data =
        store.documents['${FirestoreCreditCardsRepository.collection}/visa']!;
    expect(data['debtCents'], 0);
    expect(data['pendingInstallments'], 0);
    store.fromCache = true;
    final snapshot = await repository.watch().first;
    expect(snapshot.fromCache, isTrue);
    expect(snapshot.cards.single.name, 'Visa del hogar');
    expect(() => snapshot.cards.clear(), throwsUnsupportedError);
    await expectLater(
      repository.create(
        'visa',
        const CreditCardSettings(name: 'Otra', closingDay: 15, dueDay: 5),
      ),
      throwsStateError,
    );
    await expectLater(
      repository.create('invalid/id', settings),
      throwsStateError,
    );
  });

  test('updates preserve debt; archive checks fresh balances and pending installments and is retry-safe', () async {
    final store = MemoryDocumentStore();
    final repository = FirestoreCreditCardsRepository(store);
    await repository.create('visa', settings);
    final path = '${FirestoreCreditCardsRepository.collection}/visa';
    store.documents[path]!.addAll({
      'debtCents': 1001,
      'pendingInstallments': 2,
    });
    await repository.update(
      'visa',
      const CreditCardSettings(name: 'Visa nueva', closingDay: 31, dueDay: 10),
    );
    expect(store.documents[path]!['debtCents'], 1001);
    expect(store.documents[path]!['pendingInstallments'], 2);
    await expectLater(repository.archive('visa'), throwsStateError);
    store.documents[path]!['debtCents'] = 0;
    await expectLater(repository.archive('visa'), throwsStateError);
    store.documents[path]!['pendingInstallments'] = 0;
    store.commitFailure = const DataFailure('unavailable');
    await expectLater(repository.archive('visa'), throwsA(isA<DataFailure>()));
    expect(store.documents[path]!['archived'], isFalse);
    await repository.archive('visa');
    await repository.archive('visa');
    expect(store.documents[path]!['archived'], isTrue);
    await expectLater(repository.update('visa', settings), throwsStateError);
    await expectLater(repository.archive('missing'), throwsStateError);
  });

  test('viewer, cached profile, offline data and failed sync cannot write; initial failures are not confirmed zero debt', () async {
    for (final scenario in ['viewer', 'profile', 'cache', 'error']) {
      final repository = MemoryCreditCards();
      final model = CreditCardsViewModel(
        repository: repository,
        purchasesRepository: MemoryCardPurchases(),
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: scenario == 'viewer' ? UserRole.viewer : UserRole.admin,
        profileFromCache: scenario == 'profile',
      );
      expect(model.totalDebtCents, isNull);
      await flush();
      if (scenario == 'cache') {
        repository.publish([card], fromCache: true);
        await flush();
      }
      if (scenario == 'error') {
        repository.updates.addError(const DataFailure('permission-denied'));
        await flush();
      }
      expect(model.canWrite, isFalse);
      expect(await model.save('new', settings, creating: true), isNotNull);
      expect(await model.archive('visa'), isNotNull);
      expect(repository.writes, 0);
      if (scenario == 'error') expect(model.totalDebtCents, isNull);
      model.dispose();
      await repository.updates.close();
    }
  });

  test('ViewModel prevents duplicate saves, preserves confirmed cards after failure and responds to profile/cache changes', () async {
    final repository = MemoryCreditCards();
    final model = CreditCardsViewModel(
      repository: repository,
      purchasesRepository: MemoryCardPurchases(),
      paymentsRepository: MemoryCardPayments(),
      accountsRepository: MemoryAccounts(),
      role: UserRole.admin,
      clock: () => DateTime(2026, 11, 11),
    );
    await flush();
    repository.publish([card]);
    await flush();
    final completion = Completer<void>();
    repository.pendingSave = completion.future;
    repository.failure = const DataFailure('unavailable');
    final operation = model.save('new', settings, creating: true);
    expect(model.busy, isTrue);
    expect(await model.save('new', settings, creating: true), isNotNull);
    expect(repository.writes, 1);
    completion.complete();
    expect(await operation, isNotNull);
    expect(model.cards.single.id, 'visa');
    expect(model.busy, isFalse);
    expect(model.cycleFor(card).dueDate, DateTime(2026, 12, 5));
    model.updateProfileCache(true);
    expect(model.canWrite, isFalse);
    model.updateProfileCache(false);
    expect(model.canWrite, isTrue);
    expect(() => model.active.clear(), throwsUnsupportedError);
    model.dispose();
    await repository.updates.close();
  });

  testWidgets(
    'store credit opens the installment form without requesting a closing day',
    (tester) async {
      final repository = MemoryCreditCards();
      final model = CreditCardsViewModel(
        repository: repository,
        purchasesRepository: MemoryCardPurchases(),
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: UserRole.admin,
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(
        MaterialApp(home: CreditCardsScreen(model: model)),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Agregar crédito de almacén'));
      expect(find.text('Día de corte'), findsNothing);
      await tester.enterText(find.byType(TextFormField), 'Casa Centro');
      await tap(find.byKey(const ValueKey('card-due-day')));
      await tap(find.text('Día 5').last);
      await tap(find.text('Guardar y agregar cuotas'));
      expect(repository.savedSettings!.name, 'Casa Centro');
      expect(repository.savedSettings!.isStoreCredit, isTrue);
      expect(repository.savedSettings!.dueDay, 5);
      expect(find.text('Compra a crédito en almacén'), findsOneWidget);
      expect(find.text('Número de cuotas'), findsOneWidget);
      final credit = model.active.single;
      expect(
        model.suggestedFirstMonth(credit, DateTime(2026, 12, 6)),
        DateTime(2027, 1),
      );
      expect(
        model.suggestedFirstMonth(credit, DateTime(2026, 12, 4)),
        DateTime(2026, 12),
      );
      expect(model.nextStoreDueDate(credit), isNull);
    },
  );

  testWidgets(
    'card form validates required fields, retains its ID on failed save and shows the confirmed card',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryCreditCards();
      final model = CreditCardsViewModel(
        repository: repository,
        purchasesRepository: MemoryCardPurchases(),
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: UserRole.admin,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          home: CreditCardsScreen(model: model),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No hay tarjetas ni créditos activos'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
      await tester.tap(find.text('Agregar tarjeta'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar tarjeta'));
      await tester.tap(find.text('Guardar tarjeta'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe el nombre de la tarjeta.'), findsOneWidget);
      expect(find.text('Selecciona un día.'), findsNWidgets(2));
      await tester.enterText(find.byType(TextFormField), 'Visa del hogar');
      for (final (key, day) in [
        ('card-closing-day', 15),
        ('card-due-day', 5),
      ]) {
        final field = find.byKey(ValueKey(key));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Día $day').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Día $day').last);
        await tester.pumpAndSettle();
      }
      repository.failure = const DataFailure('unavailable');
      await tester.ensureVisible(find.text('Guardar tarjeta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar tarjeta'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No se confirmó el guardado. Revisa tu conexión e intenta nuevamente.',
        ),
        findsOneWidget,
      );
      final id = repository.savedId;
      expect(repository.savedSettings!.closingDay, 15);
      repository.failure = null;
      await tester.ensureVisible(find.text('Guardar tarjeta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar tarjeta'));
      await tester.pumpAndSettle();
      expect(repository.savedId, id);
      expect(find.text('Visa del hogar'), findsOneWidget);
      expect(find.text('Tarjeta creada.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  testWidgets(
    'viewer sees cached cards with large text and cannot access editing',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryCreditCards()
        ..current = CreditCardsSnapshot(cards: [card], fromCache: true);
      final model = CreditCardsViewModel(
        repository: repository,
        purchasesRepository: MemoryCardPurchases(),
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: UserRole.viewer,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: CreditCardsScreen(model: model),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Agregar tarjeta'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await tester.scrollUntilVisible(find.text('Visa del hogar'), 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await repository.updates.close();
    },
  );

  testWidgets(
    'cards open inside Cuentas, keep the navigation and return to bank accounts',
    (tester) async {
      final repository = MemoryCreditCards();
      final catalogs = MemoryCatalogs();
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          home: AccountsScreen(
            role: UserRole.admin,
            profileFromCache: false,
            onSignOut: () {},
            accountsRepository: MemoryAccounts(),
            catalogsRepository: catalogs,
            movementsRepository: MemoryMovements(),
            transfersRepository: MemoryTransfers(),
            creditCardsRepository: repository,
            cardPurchasesRepository: MemoryCardPurchases(),
            cardPaymentsRepository: MemoryCardPayments(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Cuentas'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Tarjetas y créditos'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tarjetas y créditos'));
      await tester.pumpAndSettle();
      expect(find.text('Tus tarjetas y créditos'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byTooltip('Registrar'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Tus tarjetas y créditos'), findsNothing);
      expect(find.text('Cuentas bancarias'), findsWidgets);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await repository.updates.close();
      await catalogs.updates.close();
    },
  );
}
