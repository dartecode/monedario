import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:monedario/data/services/expense_reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/recurring_repository.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/payment_due.dart';
import 'package:monedario/domain/models/recurring_expense.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';

import 'catalogs_test.dart'
    show MemoryAccounts, MemoryCatalogs, MemoryTransfers, mobileSize;
import 'support/memory_card_payments.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_credit_cards.dart';
import 'support/memory_document_store.dart';

RecurringExpense bill(
  DateTime date, {
  Frequency frequency = Frequency.monthly,
  int? cents,
}) => RecurringExpense(
  id: 'water',
  name: 'Agua',
  category: MovementCategory.housing,
  amountCents: cents,
  firstDue: date,
  frequency: frequency,
);

void main() {
  testWidgets(
    'Android schedules once, cancels paid alerts and respects permissions',
    (tester) async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      final scheduled = <int, Map>{};
      var allowed = true;
      var writes = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'initialize':
            return true;
          case 'areNotificationsEnabled':
            return allowed;
          case 'pendingNotificationRequests':
            return scheduled.values.toList();
          case 'zonedSchedule':
            writes++;
            scheduled[call.arguments['id']] = call.arguments;
            return null;
          case 'cancel':
            scheduled.remove(call.arguments['id']);
            return null;
          default:
            throw StateError(call.method);
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final service = ExpenseReminders();
      final series = bill(DateTime(2099, 3, 1));
      final dues = series.pending({}, DateTime(2099), upcoming: 2);
      await service.replace(dues);
      expect(scheduled.length, 6);
      await service.replace(dues);
      expect(writes, 6);
      await service.replace(dues.skip(1));
      expect(scheduled.length, 3);
      expect(
        scheduled.values.every((e) => e['payload'].startsWith(dues.last.id)),
        isTrue,
      );
      PaymentDue card(int day) => PaymentDue(
        id: 'card_visa_2099_3',
        title: 'Tarjeta · Visa',
        date: DateTime(2099, 3, day),
      );
      await service.replace([...dues.skip(1), card(5)]);
      expect(scheduled, hasLength(6));
      await service.replace([...dues.skip(1), card(9)]);
      final alerts = scheduled.values.where((e) => e['title'] == card(9).title);
      expect(alerts, hasLength(3));
      expect(alerts.every((e) => e['body'] == 'Vence el 9/3/2099.'), isTrue);
      await service.replace(dues.skip(1));
      expect(scheduled, hasLength(3));
      await service.replace([
        ...series.pending({}, DateTime(2099), upcoming: 22),
        card(5),
      ]);
      expect(scheduled, hasLength(60));
      expect(alerts, hasLength(3));
      allowed = false;
      await service.replace(dues);
      expect(scheduled, isEmpty);
    },
  );

  test(
    'monthly and yearly dates recover the anchor, weekly crosses a year',
    () {
      final monthly = bill(DateTime(2028, 1, 31));
      expect(monthly.dateAt(1), DateTime(2028, 2, 29));
      expect(monthly.dateAt(2), DateTime(2028, 3, 31));
      final yearly = bill(DateTime(2028, 2, 29), frequency: Frequency.yearly);
      expect(yearly.dateAt(1), DateTime(2029, 2, 28));
      expect(yearly.dateAt(4), DateTime(2032, 2, 29));
      expect(
        bill(DateTime(2026, 12, 28), frequency: Frequency.weekly).dateAt(1),
        DateTime(2027, 1, 4),
      );
    },
  );

  test(
    'pending includes arrears and next unpaid, alerts use Ecuador at 20:00',
    () {
      final series = bill(DateTime(2026, 1, 8));
      final pending = series.pending({
        'rec_water_20260208',
      }, DateTime(2026, 3, 8)).toList();
      expect(pending.map((d) => d.date.month), [1, 3, 4]);
      expect(pending.first.reminders(DateTime.utc(2026)), [
        DateTime.utc(2026, 1, 2, 1),
        DateTime.utc(2026, 1, 6, 1),
        DateTime.utc(2026, 1, 8, 1),
      ]);
      expect(pending.first.reminders(DateTime.utc(2026, 1, 6, 1)), [
        DateTime.utc(2026, 1, 8, 1),
      ]);
    },
  );

  test(
    'creation, pause, resume and finalization never touch a balance',
    () async {
      final store = MemoryDocumentStore();
      final repo = RecurringRepository(store);
      final item = bill(DateTime(2026, 1, 31), cents: 511);
      await repo.create(item);
      Future<RecurringExpense> read() async =>
          (await repo.watch().first).items.single;
      expect((await read()).amountCents, 511);
      expect((await read()).firstDue, item.firstDue);
      await repo.change(item, SeriesStatus.paused);
      expect((await read()).pending({}, DateTime(2026)), isEmpty);
      await repo.change(await read(), SeriesStatus.active);
      expect((await read()).pending({}, DateTime(2026)), isNotEmpty);
      await repo.change(await read(), SeriesStatus.ended);
      await expectLater(
        repo.change(await read(), SeriesStatus.active),
        throwsStateError,
      );
      expect(store.documents.length, 1);
    },
  );

  test(
    'variable payment uses real date, is retry safe and deletion reopens due',
    () async {
      final store = MemoryDocumentStore();
      const bank = 'households/shared/accounts/account';
      store.documents[bank] = {'balanceCents': 9000, 'archived': false};
      final repo = FirestoreMovementsRepository(store);
      final date = DateTime(2026, 1, 1);
      final series = bill(date);
      await RecurringRepository(store).create(series);
      final id = series.pending({}, date).first.id;
      final payment = Movement(
        id: id,
        accountId: 'account',
        type: MovementType.expense,
        amountCents: 1243,
        date: DateTime(2026, 1, 6),
        category: series.category,
        description: series.name,
      );
      store.retryTransactionOnce = true;
      await repo.save(payment, creating: true);
      await repo.save(payment, creating: true);
      expect(store.documents[bank]!['balanceCents'], 7757);
      final paid = (await repo.watch().first).movements.single;
      expect(paid.date, payment.date);
      expect(series.pending({paid.id}, date).single.date, DateTime(2026, 2));
      await repo.delete(id);
      expect(store.documents[bank]!['balanceCents'], 9000);
      expect(series.pending({}, date).first.id, id);
    },
  );

  for (final role in UserRole.values) {
    testWidgets('home, variable payment and permissions for ${role.name}', (
      tester,
    ) async {
      mobileSize(tester);
      final store = MemoryDocumentStore();
      const bank = 'households/shared/accounts/account';
      store.documents[bank] = {'balanceCents': 9000, 'archived': false};
      final recurring = RecurringRepository(store);
      await recurring.create(
        bill(DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 3))),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AccountsScreen(
            role: role,
            profileFromCache: false,
            onSignOut: () {},
            accountsRepository: MemoryAccounts(),
            catalogsRepository: MemoryCatalogs(),
            movementsRepository: FirestoreMovementsRepository(store),
            recurringRepository: recurring,
            transfersRepository: MemoryTransfers(),
            creditCardsRepository: MemoryCreditCards(),
            cardPurchasesRepository: MemoryCardPurchases(),
            cardPaymentsRepository: MemoryCardPayments(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Gastos recurrentes');
      expect(find.text('Importe variable'), findsOneWidget);
      if (role == UserRole.admin) {
        await tap('Pagar');
        await tap('Cuenta bancaria');
        await tap('Ahorros');
        await tester.enterText(find.byType(TextFormField).first, '12.43');
        await tap('Confirmar pago');
        expect(store.documents[bank]!['balanceCents'], 7757);
        await tap('Nuevo gasto');
        await tester.enterText(find.byType(TextFormField).first, 'Luz');
        await tap('Categoría');
        await tap('🏠  Hogar');
        await tap('Importe variable');
        await tap('Guardar recurrencia');
        expect((await recurring.watch().first).items.length, 2);
      } else {
        expect(find.text('Pagar'), findsNothing);
        expect(find.text('Nuevo gasto'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}
