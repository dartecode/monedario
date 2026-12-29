import 'package:flutter/material.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/card_payment.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/data/repositories/recurring_repository.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/recurring_expense.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';

import 'catalogs_test.dart'
    show MemoryAccounts, MemoryCatalogs, MemoryTransfers, mobileSize;
import 'support/memory_card_payments.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_credit_cards.dart';
import 'support/memory_document_store.dart';

void main() {
  for (final role in UserRole.values) {
    testWidgets('agenda, calendar, period and permissions for ${role.name}', (
      tester,
    ) async {
      mobileSize(tester);
      final now = DateTime.now();
      final today = DateUtils.dateOnly(now);
      final month = DateTime(now.year, now.month);
      final store = MemoryDocumentStore();
      final recurring = RecurringRepository(store);
      await recurring.create(
        RecurringExpense(
          id: 'agua',
          name: 'Agua',
          category: MovementCategory.housing,
          amountCents: null,
          firstDue: today,
          frequency: Frequency.weekly,
        ),
      );
      final cards = MemoryCreditCards()
        ..publish([
          for (final id in ['Visa', 'Casa'])
            CreditCard(
              id: id,
              settings: CreditCardSettings(
                name: id,
                closingDay: id == 'Casa' ? null : 2,
                dueDay: now.day,
              ),
            ),
        ]);
      final purchases = MemoryCardPurchases()
        ..publish([
          for (final id in ['Visa', 'Casa'])
            CardPurchase(
              id: id,
              cardId: id,
              description: 'Compra',
              category: MovementCategory.housing,
              date: DateTime(now.year, now.month - 1),
              totalCents: id == 'Casa' ? 2000 : 4000,
              installments: 2,
              previouslyPaid: 0,
              firstMonth: DateTime(now.year, now.month - 1),
            ),
        ]);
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
            creditCardsRepository: cards,
            cardPurchasesRepository: purchases,
            cardPaymentsRepository: MemoryCardPayments(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        if (target.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(target);
        }
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Vencimientos');
      expect(find.text(r'$30.00'), findsOneWidget);
      expect(find.text('Vencidos'), findsOneWidget);
      await tap('Calendario');
      await tap('Tarjetas');
      await tap('${today.day}');
      expect(find.text('Tarjeta · Visa'), findsOneWidget);
      expect(find.text('Crédito · Casa'), findsNothing);
      if (role == UserRole.admin) {
        await tap('Pagar');
        expect(find.text(paymentMonthKey(month)), findsWidgets);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        expect(find.text('Pagar'), findsNothing);
      }
      await tap('Almacenes');
      expect(find.text('Crédito · Casa'), findsOneWidget);
      await tap('Recurrentes');
      expect(find.text('Por definir'), findsOneWidget);
      await tester.tap(find.byTooltip('Mes siguiente'));
      await tester.pumpAndSettle();
      final last = DateTime(now.year, now.month + 2, 0);
      final count = [
        for (var day = 1; day <= last.day; day++)
          DateTime(last.year, last.month, day),
      ].where((day) => day.weekday == today.weekday).length;
      expect(find.text('Importes variables sin sumar: $count'), findsOneWidget);
      if (role == UserRole.admin) {
        await tester.ensureVisible(find.text('Pagar').first);
        await tap('Pagar');
        expect(find.text('Pagar Agua'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}
