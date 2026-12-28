import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/card_purchases_repository.dart';
import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/ui/core/theme.dart';
import 'package:monedario/ui/features/credit_cards/view_models/credit_cards_view_model.dart';
import 'package:monedario/ui/features/credit_cards/views/card_purchase_form.dart';
import 'package:monedario/ui/features/credit_cards/views/credit_cards_screen.dart';

import 'support/memory_card_purchases.dart';
import 'support/memory_card_payments.dart';
import 'catalogs_test.dart' show MemoryAccounts;
import 'support/memory_credit_cards.dart';
import 'support/memory_document_store.dart';

const settings = CreditCardSettings(name: 'Visa', closingDay: 15, dueDay: 5);
const card = CreditCard(id: 'visa', settings: settings);
CardPurchase purchase({
  String id = 'purchase',
  int total = 60000,
  int count = 6,
  int paid = 0,
  MovementCategory category = MovementCategory.housing,
  DateTime? firstMonth,
}) => CardPurchase(
  id: id,
  cardId: 'visa',
  description: 'Refrigeradora',
  category: category,
  date: DateTime(2026, 11, 15),
  totalCents: total,
  installments: count,
  firstMonth: firstMonth ?? DateTime(2026, 12),
  previouslyPaid: paid,
);
Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('editing reverses the previous contribution, preserves other purchases and deletion is atomic and retryable', () async {
    final store = MemoryDocumentStore();
    final cards = FirestoreCreditCardsRepository(store);
    final repository = FirestoreCardPurchasesRepository(store);
    await cards.create('visa', settings);
    await repository.create(purchase(paid: 2));
    await repository.create(
      purchase(id: 'other', total: 10001, count: 3, paid: 1),
    );
    final cardPath = '${FirestoreCreditCardsRepository.collection}/visa';
    final path = '${FirestoreCardPurchasesRepository.collection}/purchase';
    final createdAt = store.documents[path]!['createdAt'];
    store.documents['households/shared/accounts/bank'] = {
      'balanceCents': 50000,
    };
    final corrected = purchase(
      total: 90001,
      count: 3,
      paid: 1,
      firstMonth: DateTime(2027, 1),
    );
    store.retryTransactionOnce = true;
    await repository.update(corrected);
    await repository.update(corrected);
    expect(
      store.documents[cardPath]!['debtCents'],
      corrected.remainingCents + 6667,
    );
    expect(store.documents[cardPath]!['pendingInstallments'], 4);
    expect(store.documents[path]!['createdAt'], createdAt);
    expect(
      (await repository.watch().first).purchases
          .where((p) => p.id == corrected.id)
          .single
          .firstMonth,
      DateTime(2027, 1),
    );
    store.documents['households/shared/catalogs/housing'] = {
      'kind': 'category',
      'type': 'expense',
      'active': false,
    };
    await repository.update(purchase(total: 30000, count: 3, paid: 1));
    expect(store.documents[cardPath]!['debtCents'], 26667);
    store.commitFailure = const DataFailure('unavailable');
    await expectLater(
      repository.delete('purchase'),
      throwsA(isA<DataFailure>()),
    );
    expect(store.documents.containsKey(path), isTrue);
    expect(store.documents[cardPath]!['debtCents'], 26667);
    await repository.delete('purchase');
    await repository.delete('purchase');
    expect(store.documents[cardPath]!['debtCents'], 6667);
    expect(store.documents[cardPath]!['pendingInstallments'], 2);
    await expectLater(repository.update(corrected), throwsStateError);
    await repository.delete('other');
    expect(store.documents[cardPath]!['debtCents'], 0);
    expect(store.documents[cardPath]!['pendingInstallments'], 0);
    expect(
      store.documents['households/shared/accounts/bank']!['balanceCents'],
      50000,
    );
    expect(
      store.documents.keys.where((key) => key.contains('/movements/')),
      isEmpty,
    );
    await cards.archive('visa');
  });

  test('corrections reject inactive replacement categories and archived cards without losing the purchase', () async {
    final store = MemoryDocumentStore();
    final cards = FirestoreCreditCardsRepository(store);
    final repository = FirestoreCardPurchasesRepository(store);
    await cards.create('visa', settings);
    await repository.create(purchase());
    store.documents['households/shared/catalogs/leisure'] = {
      'kind': 'category',
      'type': 'expense',
      'active': false,
    };
    await expectLater(
      repository.update(purchase(category: MovementCategory.leisure)),
      throwsStateError,
    );
    store.documents['${FirestoreCreditCardsRepository.collection}/visa']!['archived'] =
        true;
    await expectLater(
      repository.update(purchase(total: 10000)),
      throwsStateError,
    );
    await expectLater(repository.delete('purchase'), throwsStateError);
    expect(
      store
          .documents['${FirestoreCardPurchasesRepository.collection}/purchase']!['totalCents'],
      60000,
    );
  });

  test(
    'installments preserve every cent, past payments and month/year boundaries',
    () {
      for (final total in [1, 100, 101, 10001, Usd.maxCents]) {
        for (final count in [1, 3, 6, 120].where((c) => c <= total)) {
          final plan = purchase(total: total, count: count);
          expect(plan.validate(), isNull);
          final amounts = [for (var n = 1; n <= count; n++) plan.amountFor(n)];
          expect(amounts.reduce((a, b) => a + b), total);
          expect(amounts.first - amounts.last, inInclusiveRange(0, 1));
          for (final paid in [0, count ~/ 2, count]) {
            expect(
              purchase(total: total, count: count, paid: paid).remainingCents,
              amounts.skip(paid).fold<int>(0, (sum, value) => sum + value),
            );
          }
        }
      }
      final historical = purchase(total: 10000, count: 3, paid: 1);
      expect(historical.amountFor(1), 3334);
      expect(historical.remainingCents, 6666);
      expect(historical.monthFor(2), DateTime(2027, 1));
      expect(() => historical.amountFor(0), throwsRangeError);
      expect(() => historical.monthFor(4), throwsRangeError);
      for (final invalid in [
        purchase(total: 0),
        purchase(total: 1, count: 2),
        purchase(count: 121),
        purchase(count: 0),
        purchase(paid: -1),
        purchase(paid: 7),
        purchase(category: MovementCategory.salary),
        purchase(firstMonth: DateTime(2026, 10)),
        purchase(firstMonth: DateTime(2100, 12)),
      ]) {
        expect(invalid.validate(), isNotNull);
      }
    },
  );

  test('creation is atomic and idempotent; prior installments never affect banks or paid expenses', () async {
    final store = MemoryDocumentStore();
    final cards = FirestoreCreditCardsRepository(store);
    final repository = FirestoreCardPurchasesRepository(store);
    await cards.create('visa', settings);
    store.documents['households/shared/accounts/bank'] = {
      'balanceCents': 12345,
    };
    final previous = purchase(paid: 2);
    store.retryTransactionOnce = true;
    await repository.create(previous);
    // Firebase Timestamp.toDate() returns local DateTimes, including when the
    // stored calendar fields were encoded in UTC. A retry must compare instants.
    final record = store
        .documents['${FirestoreCardPurchasesRepository.collection}/${previous.id}']!;
    for (final field in ['date', 'firstMonth']) {
      record[field] = (record[field] as DateTime).toLocal();
    }
    await repository.create(previous);
    final data = store.documents['households/shared/creditCards/visa']!;
    expect(data['debtCents'], 40000);
    expect(data['pendingInstallments'], 4);
    expect(
      store.documents['households/shared/accounts/bank']!['balanceCents'],
      12345,
    );
    expect(
      store.documents.keys.where((key) => key.contains('/movements/')),
      isEmpty,
    );
    await expectLater(cards.archive('visa'), throwsStateError);
    await expectLater(
      repository.create(purchase(total: 60001)),
      throwsStateError,
    );
    final snapshot = await repository.watch().first;
    expect(snapshot.purchases.single.previouslyPaid, 2);
    expect(snapshot.purchases.single.date, DateTime(2026, 11, 15));
    expect(snapshot.purchases.single.firstMonth, DateTime(2026, 12));
    expect(() => snapshot.purchases.clear(), throwsUnsupportedError);
    await cards.update(
      'visa',
      const CreditCardSettings(name: 'Visa nueva', closingDay: 20, dueDay: 10),
    );
    expect(
      store.documents['households/shared/creditCards/visa']!['debtCents'],
      40000,
    );
    store.commitFailure = const DataFailure('unavailable');
    await expectLater(
      repository.create(purchase(id: 'failed')),
      throwsA(isA<DataFailure>()),
    );
    expect(
      store.documents.containsKey(
        '${FirestoreCardPurchasesRepository.collection}/failed',
      ),
      isFalse,
    );
    expect(
      store.documents['households/shared/creditCards/visa']!['debtCents'],
      40000,
    );
  });

  test('repository rejects archived/missing cards, inactive categories and overflowing debt', () async {
    final store = MemoryDocumentStore();
    final repository = FirestoreCardPurchasesRepository(store);
    await expectLater(repository.create(purchase()), throwsStateError);
    await FirestoreCreditCardsRepository(store).create('visa', settings);
    final data = store.documents['households/shared/creditCards/visa']!;
    data['archived'] = true;
    await expectLater(repository.create(purchase()), throwsStateError);
    data['archived'] = false;
    store.documents['households/shared/catalogs/housing'] = {
      'kind': 'category',
      'type': 'expense',
      'active': false,
    };
    await expectLater(repository.create(purchase()), throwsStateError);
    store.documents.remove('households/shared/catalogs/housing');
    data['debtCents'] = Usd.maxCents;
    await expectLater(repository.create(purchase()), throwsStateError);
    expect(
      store.documents.keys.where((key) => key.contains('/cardPurchases/')),
      isEmpty,
    );
  });

  test('viewer, cache, profile and sync failures block purchases; duplicate commands do not write', () async {
    for (final scenario in [
      'viewer',
      'cache',
      'profile',
      'error',
      'cards-cache',
    ]) {
      final cards = MemoryCreditCards()..publish([card]);
      final purchases = MemoryCardPurchases();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchases,
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: scenario == 'viewer' ? UserRole.viewer : UserRole.admin,
        profileFromCache: scenario == 'profile',
      );
      await flush();
      if (scenario == 'cache') purchases.publish([], fromCache: true);
      if (scenario == 'cards-cache') cards.publish([card], fromCache: true);
      if (scenario == 'error') {
        purchases.updates.addError(const DataFailure('unavailable'));
      }
      await flush();
      expect(await model.createPurchase(purchase()), isNotNull);
      expect(await model.updatePurchase(purchase()), isNotNull);
      expect(await model.deletePurchase(purchase()), isNotNull);
      expect(purchases.writes, 0);
      model.dispose();
      await cards.updates.close();
      await purchases.updates.close();
    }
    final cards = MemoryCreditCards()..publish([card]);
    final purchases = MemoryCardPurchases();
    final model = CreditCardsViewModel(
      repository: cards,
      purchasesRepository: purchases,
      paymentsRepository: MemoryCardPayments(),
      accountsRepository: MemoryAccounts(),
      role: UserRole.admin,
    );
    await flush();
    expect(
      model.suggestedFirstMonth(card, DateTime(2026, 11, 15)),
      DateTime(2026, 12),
    );
    expect(
      model.suggestedFirstMonth(card, DateTime(2026, 11, 16)),
      DateTime(2027, 1),
    );
    final pending = Completer<void>();
    purchases.pendingSave = pending.future;
    final first = model.createPurchase(purchase());
    expect(await model.createPurchase(purchase()), isNotNull);
    expect(purchases.writes, 1);
    pending.complete();
    expect(await first, isNull);
    await flush();
    purchases.updates.addError(const DataFailure('unavailable'));
    await flush();
    expect(model.purchasesFor('visa').single.id, 'purchase');
    expect(model.canCreatePurchase, isFalse);
    model.retryPurchases();
    await flush();
    expect(model.canCreatePurchase, isTrue);
    model.updateProfileCache(true);
    expect(model.canCreatePurchase, isFalse);
    model.dispose();
    await cards.updates.close();
    await purchases.updates.close();
  });

  testWidgets(
    'purchase form validates, previews prior installments and retries with the same ID',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cards = MemoryCreditCards()..publish([card]);
      final purchases = MemoryCardPurchases();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchases,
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
      await tester.ensureVisible(find.text('Registrar compra'));
      await tester.tap(find.text('Registrar compra'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.tap(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(find.text('Describe la compra.'), findsOneWidget);
      expect(find.text('Selecciona una categoría de gasto.'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Refrigeradora');
      await tester.enterText(fields.at(1), '600.00');
      final category = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(category);
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(find.text('🏠 Hogar').last);
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(2), '6');
      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(3), '2');
      await tester.pumpAndSettle();
      expect(find.text(r'Pendiente: $400.00'), findsOneWidget);
      purchases.failure = const DataFailure('unavailable');
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.tap(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(find.byType(CardPurchaseForm), findsOneWidget);
      final id = purchases.saved!.id;
      expect(purchases.saved!.previouslyPaid, 2);
      purchases.failure = null;
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.tap(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(purchases.saved!.id, id);
      expect(find.byType(CardPurchaseForm), findsNothing);
      await tester.ensureVisible(find.text('🏠 Refrigeradora'));
      await tester.tap(find.text('🏠 Refrigeradora'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pagada antes de Monedario'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchases.updates.close();
    },
  );

  testWidgets(
    'purchase form actions remain reachable with large text, keyboard and system padding',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetViewInsets);
      final cards = MemoryCreditCards()..publish([card]);
      final purchases = MemoryCardPurchases();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchases,
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: UserRole.admin,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: CardPurchaseForm(model: model, card: card),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('Guardar compra')).dy,
        lessThanOrEqualTo(420),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchases.updates.close();
    },
  );

  testWidgets(
    'viewer can inspect cached purchases and installment details without registration controls',
    (tester) async {
      final cards = MemoryCreditCards()..publish([card], fromCache: true);
      final purchases = MemoryCardPurchases()
        ..publish([purchase(paid: 2)], fromCache: true);
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchases,
        paymentsRepository: MemoryCardPayments(),
        accountsRepository: MemoryAccounts(),
        role: UserRole.viewer,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          home: CreditCardsScreen(model: model),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Registrar compra'), findsNothing);
      expect(find.text('Editar compra'), findsNothing);
      expect(find.text('Eliminar compra'), findsNothing);
      await tester.ensureVisible(find.text('🏠 Refrigeradora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🏠 Refrigeradora'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Próxima cuota: 3 de 6'), findsOneWidget);
      expect(find.textContaining('Pagada antes de Monedario'), findsWidgets);
      expect(purchases.writes, 0);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchases.updates.close();
    },
  );

  testWidgets(
    'an existing purchase is prefilled, corrected and deleted only after confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cards = MemoryCreditCards()..publish([card]);
      final purchases = MemoryCardPurchases()..publish([purchase(paid: 2)]);
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchases,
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
      await tester.ensureVisible(find.text('🏠 Refrigeradora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🏠 Refrigeradora'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Editar compra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar compra'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(
        tester.widget<TextFormField>(fields.at(0)).controller!.text,
        'Refrigeradora',
      );
      expect(
        tester.widget<TextFormField>(fields.at(1)).controller!.text,
        '600.00',
      );
      expect(tester.widget<TextFormField>(fields.at(2)).controller!.text, '6');
      expect(tester.widget<TextFormField>(fields.at(3)).controller!.text, '2');
      expect(find.text('Primera cuota: 12/2026'), findsOneWidget);
      await tester.enterText(fields.at(0), 'Refrigeradora corregida');
      await tester.enterText(fields.at(1), '900.00');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      purchases.failure = const DataFailure('unavailable');
      await tester.tap(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(find.byType(CardPurchaseForm), findsOneWidget);
      expect(purchases.writes, 1);
      expect(
        find.text(
          'No se confirmó el guardado. Revisa tu conexión e intenta nuevamente.',
        ),
        findsOneWidget,
      );
      expect(purchases.current.purchases.single.totalCents, 60000);
      purchases.failure = null;
      await tester.ensureVisible(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar compra'));
      await tester.pumpAndSettle();
      expect(purchases.saved!.id, 'purchase');
      expect(purchases.saved!.remainingCents, 60000);
      expect(purchases.saved!.firstMonth, DateTime(2026, 12));
      await tester.ensureVisible(find.text('Eliminar compra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar compra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(purchases.current.purchases, hasLength(1));
      await tester.tap(find.text('Eliminar compra'));
      await tester.pumpAndSettle();
      purchases.failure = const DataFailure('unavailable');
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(purchases.current.purchases, hasLength(1));
      purchases.failure = null;
      await tester.tap(find.text('Eliminar compra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(purchases.current.purchases, isEmpty);
      expect(find.text('🏠 Refrigeradora corregida'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchases.updates.close();
    },
  );
}
