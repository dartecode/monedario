import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/card_payments_repository.dart';
import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/data/repositories/card_purchases_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/card_payment.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/dashboard_report.dart';
import 'package:monedario/domain/models/data_failure.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/ui/core/theme.dart';
import 'package:monedario/ui/features/credit_cards/view_models/credit_cards_view_model.dart';
import 'package:monedario/ui/features/credit_cards/views/credit_cards_screen.dart';
import 'package:monedario/ui/features/credit_cards/views/card_payment_form.dart';

import 'catalogs_test.dart' show MemoryAccounts, mobileSize;
import 'support/memory_card_payments.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_credit_cards.dart';
import 'support/memory_document_store.dart';

const card = CreditCard(
  id: 'visa',
  settings: CreditCardSettings(name: 'Visa', closingDay: 15, dueDay: 5),
  debtCents: 59000,
  pendingInstallments: 8,
);
List<CardPurchase> purchases({
  List<int> fridgePaid = const [],
  List<int> clothesPaid = const [],
}) => [
  CardPurchase(
    id: 'fridge',
    cardId: 'visa',
    description: 'Refrigeradora',
    category: MovementCategory.housing,
    date: DateTime(2026, 11, 1),
    totalCents: 60000,
    installments: 6,
    firstMonth: DateTime(2026, 11),
    previouslyPaid: 1,
    paidInstallments: fridgePaid,
  ),
  CardPurchase(
    id: 'clothes',
    cardId: 'visa',
    description: 'Ropa',
    category: MovementCategory.leisure,
    date: DateTime(2026, 12, 1),
    totalCents: 9000,
    installments: 3,
    firstMonth: DateTime(2026, 12),
    paidInstallments: clothesPaid,
  ),
];
CardPayment payment() => CardPayment(
  id: 'confirmed',
  cardId: 'visa',
  accountId: 'account',
  date: DateTime(2027, 2, 7),
  period: '2026-12',
  totalCents: 13000,
  items: CardPaymentItem.forPeriod(purchases(), 'visa', DateTime(2026, 12)),
);
Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('card reminders group purchases and follow payment and reversal', () async {
    final plans = MemoryCardPurchases()..publish(purchases());
    final model = CreditCardsViewModel(
      repository: MemoryCreditCards()..publish([card]),
      purchasesRepository: plans,
      paymentsRepository: MemoryCardPayments(),
      accountsRepository: MemoryAccounts(),
      role: UserRole.viewer,
    );
    addTearDown(model.dispose);
    await flush();
    expect(model.pendingDues, hasLength(5));
    expect(model.pendingDues.first.date, DateTime(2026, 12, 5));
    plans.publish(purchases(fridgePaid: [2], clothesPaid: [1]));
    await flush();
    expect(model.pendingDues.first.date, DateTime(2027, 1, 5));
    plans.publish(purchases());
    await flush();
    expect(model.pendingDues.first.date, DateTime(2026, 12, 5));
  });

  test('store credit preserves historical installments and debits a payment only once', () async {
    final store = MemoryDocumentStore();
    final cards = FirestoreCreditCardsRepository(store);
    const settings = CreditCardSettings(
      name: 'Casa Centro',
      closingDay: null,
      dueDay: 31,
    );
    await cards.create('store', settings);
    await expectLater(cards.update('store', card.settings), throwsStateError);
    final plans = FirestoreCardPurchasesRepository(store);
    final plan = CardPurchase(
      id: 'oven',
      cardId: 'store',
      description: 'Horno',
      category: MovementCategory.housing,
      date: DateTime(2026, 1, 1),
      totalCents: 30001,
      installments: 3,
      previouslyPaid: 1,
      firstMonth: DateTime(2026, 1),
    );
    await plans.create(plan);
    final credit = (await cards.watch().first).cards.single;
    expect(credit.isStoreCredit, isTrue);
    expect(credit.debtCents, 20000);
    final model = CreditCardsViewModel(
      repository: cards,
      purchasesRepository: plans,
      paymentsRepository: MemoryCardPayments(),
      accountsRepository: MemoryAccounts(),
      role: UserRole.admin,
    );
    addTearDown(model.dispose);
    await flush();
    expect(model.pendingDues.map((due) => due.date), [
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
    ]);
    expect(model.nextStoreDueDate(credit), DateTime(2026, 2, 28));
    const bank = 'households/shared/accounts/account';
    store.documents[bank] = {
      'name': 'Ahorros',
      'currency': 'USD',
      'archived': false,
      'balanceCents': 50000,
    };
    final payments = FirebaseCardPaymentsRepository(store);
    final record = CardPayment(
      id: 'paid',
      cardId: 'store',
      accountId: 'account',
      date: DateTime(2026, 2, 28),
      period: '2026-02',
      totalCents: 10000,
      items: model.itemsFor('store', DateTime(2026, 2)),
    );
    for (var attempt = 0; attempt < 2; attempt++) {
      await payments.confirm(
        record,
        purchaseIds: const ['oven'],
        expectedLastPurchaseId: credit.lastPurchaseId,
      );
    }
    expect(store.documents[bank]!['balanceCents'], 40000);
    final updated = (await cards.watch().first).cards.single;
    expect(updated.pendingInstallments, 1);
    expect(updated.debtCents, 10000);
    expect((await plans.watch().first).purchases.single.nextPending, 3);
  });

  test('rejects 11 purchases before writing a partial payment', () async {
    final store = MemoryDocumentStore();
    final repository = FirebaseCardPaymentsRepository(store);
    final record = CardPayment(
      id: 'oversized',
      cardId: 'visa',
      accountId: 'account',
      date: DateTime(2027, 2, 7),
      period: '2026-12',
      totalCents: 1100,
      items: [
        for (var i = 0; i < 11; i++)
          CardPaymentItem(
            purchaseId: 'purchase$i',
            number: 1,
            amountCents: 100,
            category: MovementCategory.leisure,
            description: 'Compra $i',
          ),
      ],
    );
    await expectLater(
      repository.confirm(
        record,
        purchaseIds: record.items.map((item) => item.purchaseId).toList(),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('10 compras'),
        ),
      ),
    );
    expect(store.documents, isEmpty);
  });

  testWidgets(
    'viewer can inspect locally cached payment history without payment or cancellation actions',
    (tester) async {
      mobileSize(tester);
      final cards = MemoryCreditCards()..publish([card], fromCache: true);
      final purchaseRepo = MemoryCardPurchases()
        ..publish(
          purchases(fridgePaid: [2], clothesPaid: [1]),
          fromCache: true,
        );
      final payments = MemoryCardPayments()
        ..publish([payment()], fromCache: true);
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchaseRepo,
        paymentsRepository: payments,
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
      expect(find.text('Pagar período'), findsNothing);
      final confirmed = find.text(r'Pago confirmado · $130.00');
      await tester.ensureVisible(confirmed);
      await tester.pumpAndSettle();
      await tester.tap(confirmed);
      await tester.pumpAndSettle();
      expect(find.text('Cuenta: Ahorros'), findsOneWidget);
      expect(find.text('Anular pago'), findsNothing);
      expect(payments.writes, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchaseRepo.updates.close();
      await payments.updates.close();
    },
  );
  test('period plans exclude historical and paid installments, including holes after out-of-order cancellation', () {
    final plans = purchases(fridgePaid: [3], clothesPaid: [2]);
    expect(plans.first.remainingCents, 40000);
    expect(plans.first.paidCount, 2);
    expect(plans.first.nextPending, 2);
    expect(
      CardPaymentItem.forPeriod(plans, 'visa', DateTime(2026, 11)),
      isEmpty,
    );
    expect(
      CardPaymentItem.forPeriod(
        plans,
        'visa',
        DateTime(2026, 12),
      ).map((i) => i.number),
      [2, 1],
    );
    expect(
      CardPaymentItem.forPeriod(plans, 'visa', DateTime(2027, 1)),
      isEmpty,
    );
    expect(() => plans.first.paidInstallments.clear(), throwsUnsupportedError);
  });

  test('repository serializes calendar dates and paid expenses appear exactly once on real payment date', () async {
    final store = MemoryDocumentStore();
    store.documents['${FirestoreCreditCardsRepository.collection}/visa'] = {
      'name': 'Visa',
      'closingDay': 15,
      'dueDay': 5,
      'currency': 'USD',
      'archived': false,
      'debtCents': 59000,
      'pendingInstallments': 8,
      'lastPurchaseId': null,
    };
    store.documents['households/shared/accounts/account'] = {
      'name': 'Ahorros',
      'currency': 'USD',
      'archived': false,
      'balanceCents': 100000,
    };
    store.documents['${FirestoreCardPurchasesRepository.collection}/fridge'] = {
      'cardId': 'visa',
      'description': 'Refrigeradora',
      'category': 'housing',
      'date': DateTime.utc(2026, 11, 1),
      'totalCents': 60000,
      'installments': 6,
      'firstMonth': DateTime.utc(2026, 11),
      'previouslyPaid': 1,
    };
    store.documents['${FirestoreCardPurchasesRepository.collection}/clothes'] =
        {
          'cardId': 'visa',
          'description': 'Ropa',
          'category': 'leisure',
          'date': DateTime.utc(2026, 12, 1),
          'totalCents': 9000,
          'installments': 3,
          'firstMonth': DateTime.utc(2026, 12),
          'previouslyPaid': 0,
        };
    final repository = FirebaseCardPaymentsRepository(store);
    final record = payment();
    await repository.confirm(record, purchaseIds: const ['fridge', 'clothes']);
    final written = store
        .documents['${FirebaseCardPaymentsRepository.collection}/confirmed']!;
    expect(written['date'], DateTime.utc(2027, 2, 7));
    expect(written['period'], '2026-12');
    expect(written['items'], hasLength(2));
    expect(written['status'], 'confirmed');
    final watched = await repository.watch().first;
    expect(watched.payments.single.date, DateTime(2027, 2, 7));
    final movements = FirestoreMovementsRepository(store);
    final snapshot = await movements.watch().first;
    expect(snapshot.movements, hasLength(2));
    final report = DashboardReport.calculate(
      movements: snapshot.movements,
      range: DashboardRange.month(DateTime(2027, 2)),
      accountId: 'account',
    );
    expect(report.expenseCents, 13000);
    expect(report.expenseCategories.map((c) => c.amountCents), [10000, 3000]);
    expect(
      DashboardReport.calculate(
        movements: snapshot.movements,
        range: DashboardRange.month(DateTime(2026, 12)),
      ).expenseCents,
      0,
    );
    await expectLater(
      movements.delete(snapshot.movements.first.id),
      throwsStateError,
    );
    await expectLater(
      movements.save(snapshot.movements.first, creating: false),
      throwsStateError,
    );
    await repository.cancel('confirmed');
    expect(
      store
          .documents['${FirebaseCardPaymentsRepository.collection}/confirmed']!['status'],
      'cancelled',
    );
    expect(
      store.documents['households/shared/accounts/account']!['balanceCents'],
      100000,
    );
    expect(
      store
          .documents['${FirestoreCreditCardsRepository.collection}/visa']!['debtCents'],
      59000,
    );
    expect((await movements.watch().first).movements, isEmpty);
  });

  test(
    'paid purchases cannot be edited or deleted until the payment is cancelled',
    () async {
      final store = MemoryDocumentStore();
      store.documents['${FirestoreCardPurchasesRepository.collection}/fridge'] =
          {
            'cardId': 'visa',
            'description': 'Refrigeradora',
            'category': 'housing',
            'date': DateTime.utc(2026, 11, 1),
            'totalCents': 60000,
            'installments': 6,
            'firstMonth': DateTime.utc(2026, 11),
            'previouslyPaid': 1,
            'paidInstallments': {'2': 'confirmed'},
          };
      final repository = FirestoreCardPurchasesRepository(store);
      await expectLater(repository.delete('fridge'), throwsStateError);
      await expectLater(repository.update(purchases().first), throwsStateError);
      final decoded = (await repository.watch().first).purchases.single;
      expect(decoded.remainingCents, 40000);
      expect(decoded.nextPending, 3);
    },
  );

  test('payments respect roles/cache/profile and busy state prevents duplicate confirm/cancel commands', () async {
    for (final scenario in ['viewer', 'cache', 'profile', 'error', 'online']) {
      final cards = MemoryCreditCards()..publish([card]);
      final purchaseRepo = MemoryCardPurchases()..publish(purchases());
      final payments = MemoryCardPayments();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchaseRepo,
        paymentsRepository: payments,
        accountsRepository: MemoryAccounts(),
        role: scenario == 'viewer' ? UserRole.viewer : UserRole.admin,
        profileFromCache: scenario == 'profile',
      );
      await flush();
      if (scenario == 'cache') payments.publish([], fromCache: true);
      if (scenario == 'error') {
        payments.updates.addError(const DataFailure('unavailable'));
      }
      await flush();
      if (scenario != 'online') {
        expect(await model.confirmPayment(payment()), isNotNull);
        expect(await model.cancelPayment(payment()), isNotNull);
        expect(payments.writes, 0);
      } else {
        final pending = Completer<void>();
        payments.pendingSave = pending.future;
        final first = model.confirmPayment(payment());
        expect(await model.confirmPayment(payment()), isNotNull);
        expect(await model.cancelPayment(payment()), isNotNull);
        expect(payments.writes, 1);
        pending.complete();
        expect(await first, isNull);
        await flush();
        expect(await model.cancelPayment(payment()), isNull);
        model.updateProfileCache(true);
        expect(model.canPay, isFalse);
      }
      model.dispose();
      await cards.updates.close();
      await purchaseRepo.updates.close();
      await payments.updates.close();
    }
  });

  testWidgets(
    'payment review shows categories, requires bank, retains submitted quotas on retry and can cancel',
    (tester) async {
      mobileSize(tester);
      final cards = MemoryCreditCards()..publish([card]);
      final purchaseRepo = MemoryCardPurchases()..publish(purchases());
      final payments = MemoryCardPayments();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchaseRepo,
        paymentsRepository: payments,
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
      final purchaseButton = find.widgetWithText(
        OutlinedButton,
        'Registrar compra',
      );
      final paymentButton = find.widgetWithText(FilledButton, 'Pagar período');
      final purchaseRect = tester.getRect(purchaseButton);
      final paymentRect = tester.getRect(paymentButton);
      expect(paymentRect.top - purchaseRect.bottom, greaterThanOrEqualTo(12));
      expect(paymentRect.width, purchaseRect.width);

      tester.view.physicalSize = const Size(750, 1000);
      await tester.pumpAndSettle();
      final widePurchase = tester.getRect(purchaseButton);
      final widePayment = tester.getRect(paymentButton);
      expect(widePayment.center.dy, widePurchase.center.dy);
      expect(widePayment.left - widePurchase.right, greaterThanOrEqualTo(12));
      expect(widePayment.width, widePurchase.width);

      tester.view.physicalSize = const Size(375, 1000);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pagar período'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pagar período'));
      await tester.pumpAndSettle();
      expect(find.text(r'Pago completo: $130.00'), findsOneWidget);
      expect(find.text(r'Hogar: $100.00'), findsOneWidget);
      expect(find.text(r'Ocio: $30.00'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirmar pago completo'),
            )
            .onPressed,
        isNull,
      );
      final bank = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(bank);
      await tester.pumpAndSettle();
      await tester.tap(bank);
      await tester.pumpAndSettle();
      await tester.tap(find.text(r'Ahorros · $100.00').last);
      await tester.pumpAndSettle();
      payments.failure = const DataFailure('unavailable');
      await tester.ensureVisible(find.text('Confirmar pago completo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar pago completo'));
      await tester.pumpAndSettle();
      expect(find.byType(CardPaymentForm), findsOneWidget);
      expect(payments.writes, 1);
      final id = payments.saved!.id;
      // A committed transaction may reach snapshots before the lost response.
      purchaseRepo.publish(purchases(fridgePaid: [2], clothesPaid: [1]));
      await tester.pumpAndSettle();
      expect(find.text(r'Pago completo: $130.00'), findsOneWidget);
      payments.failure = null;
      await tester.ensureVisible(find.text('Confirmar pago completo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar pago completo'));
      await tester.pumpAndSettle();
      expect(find.byType(CardPaymentForm), findsNothing);
      expect(payments.saved!.id, id);
      expect(payments.saved!.items, hasLength(2));
      final confirmed = find.text(r'Pago confirmado · $130.00');
      await tester.ensureVisible(confirmed);
      await tester.pumpAndSettle();
      await tester.tap(confirmed);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Anular pago'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anular pago'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(payments.current.payments.single.cancelled, isFalse);
      await tester.tap(find.text('Anular pago'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Anular pago'));
      await tester.pumpAndSettle();
      expect(payments.current.payments.single.cancelled, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchaseRepo.updates.close();
      await payments.updates.close();
    },
  );

  testWidgets(
    'payment form supports large text and keyboard-safe reachable actions',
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
      final purchaseRepo = MemoryCardPurchases()..publish(purchases());
      final payments = MemoryCardPayments();
      final model = CreditCardsViewModel(
        repository: cards,
        purchasesRepository: purchaseRepo,
        paymentsRepository: payments,
        accountsRepository: MemoryAccounts(),
        role: UserRole.admin,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: CardPaymentForm(model: model, card: card),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar pago completo'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('Confirmar pago completo')).dy,
        lessThanOrEqualTo(420),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await cards.updates.close();
      await purchaseRepo.updates.close();
      await payments.updates.close();
    },
  );
}
