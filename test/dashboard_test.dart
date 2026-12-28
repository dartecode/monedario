import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/app.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/features/catalogs/view_models/catalogs_view_model.dart';
import 'package:monedario/domain/models/dashboard_report.dart';
import 'package:monedario/ui/features/dashboard/views/dashboard_screen.dart';
import 'package:monedario/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/ui/features/movements/view_models/movements_view_model.dart';

import 'accounts_test.dart' show MemoryAccountsRepository;
import 'movements_test.dart' show MemoryMovementsRepository;
import 'catalogs_test.dart' show MemoryCatalogs;

Movement movement(
  String id,
  int cents,
  DateTime date, {
  String account = 'a',
  bool income = false,
  MovementCategory? category,
}) => Movement(
  id: id,
  accountId: account,
  amountCents: cents,
  date: date,
  type: income ? MovementType.income : MovementType.expense,
  category:
      category ??
      (income ? MovementCategory.salary : MovementCategory.groceries),
  description: '',
);
const active = BankAccount(
  id: 'a',
  name: 'Ahorros',
  initialBalanceCents: 50000,
  balanceCents: 58975,
  archived: false,
);
const archived = BankAccount(
  id: 'b',
  name: 'Cuenta anterior',
  initialBalanceCents: 4000,
  balanceCents: 0,
  archived: true,
);

class DashboardFixture {
  DashboardFixture({UserRole role = UserRole.viewer}) {
    accounts = AccountsViewModel(repository: accountsRepository, role: role);
    movements = MovementsViewModel(repository: movementsRepository, role: role);
    dashboard = DashboardViewModel(
      accountsModel: accounts,
      movementsModel: movements,
      today: DateTime(2026, 11, 15),
    );
  }
  final accountsRepository = MemoryAccountsRepository();
  final movementsRepository = MemoryMovementsRepository();
  late final AccountsViewModel accounts;
  late final MovementsViewModel movements;
  late final DashboardViewModel dashboard;

  void publish(List<Movement> entries, {bool cached = false}) {
    accountsRepository.updates.add(
      AccountsSnapshot(accounts: [active, archived], fromCache: cached),
    );
    movementsRepository.updates.add(
      MovementsSnapshot(movements: entries, fromCache: cached),
    );
  }

  Future<void> dispose() async {
    dashboard.dispose();
    accounts.dispose();
    movements.dispose();
    await accountsRepository.updates.close();
    await movementsRepository.updates.close();
  }
}

void main() {
  test('reports use inclusive calendar boundaries and preserve exact cents and category identity', () {
    const oldCategory = MovementCategory(
      'pets',
      'Animales',
      MovementType.expense,
      '🐶',
      active: false,
    );
    const renamed = MovementCategory(
      'pets',
      'Mascotas',
      MovementType.expense,
      '🐾',
    );
    final report = DashboardReport.calculate(
      range: DashboardRange.month(DateTime(2026, 11, 15)),
      movements: [
        movement('start', 10000, DateTime(2026, 11, 1), income: true),
        movement(
          'last',
          1001,
          DateTime(2026, 11, 30, 23, 59, 59),
          category: oldCategory,
        ),
        movement(
          'archived',
          399,
          DateTime(2026, 11, 15),
          account: 'b',
          category: renamed,
        ),
        movement('before', 7000, DateTime(2026, 10, 31, 23, 59)),
        movement('after', 8000, DateTime(2026, 12, 1)),
      ],
    );
    expect(report.incomeCents, 10000);
    expect(report.expenseCents, 1400);
    expect(report.netCents, 8600);
    expect(report.movementCount, 3);
    expect(report.expenseCategories.length, 1);
    expect(report.expenseCategories.single.category.name, 'pets');
    expect(report.expenseCategories.single.amountCents, 1400);
    expect(report.months.single.expenseCents, 1400);
    expect(() => report.months.clear(), throwsUnsupportedError);
    final day = DashboardReport.calculate(
      range: DashboardRange.inclusive(
        DateTime(2026, 11, 30),
        DateTime(2026, 11, 30),
      ),
      movements: [
        movement('last-hour', 1, DateTime(2026, 11, 30, 23, 59, 59)),
        movement('next-day', 2, DateTime(2026, 12, 1)),
      ],
    );
    expect(day.expenseCents, 1);
  });

  test('monthly series fills gaps across years and only includes partial-month selected dates', () {
    final report = DashboardReport.calculate(
      range: DashboardRange.inclusive(
        DateTime(2026, 10, 15),
        DateTime(2027, 3, 5),
      ),
      movements: [
        movement('old', 9000, DateTime(2026, 10, 14)),
        movement('first', 25, DateTime(2026, 10, 15)),
        movement('new-year', 12345, DateTime(2027, 1, 2), income: true),
        movement('last', 1, DateTime(2027, 3, 5, 23, 59)),
        movement('outside', 9000, DateTime(2027, 3, 6)),
      ],
    );
    expect(report.months.map((month) => month.month).toList(), [
      for (var i = 10; i < 16; i++) DateTime(2026, i),
    ]);
    expect(report.months[1].incomeCents, 0);
    expect(report.months[1].expenseCents, 0);
    expect(report.months[3].incomeCents, 12345);
    expect(report.incomeCents, 12345);
    expect(report.expenseCents, 26);
    expect(
      DashboardRange.month(DateTime(2024, 2))
          .contains(DateTime(2024, 2, 29, 23)),
      isTrue,
    );
    expect(
      DashboardRange.month(DateTime(2024, 2)).contains(DateTime(2024, 3, 1)),
      isFalse,
    );
    expect(
      () => DashboardRange.inclusive(
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 1),
      ),
      throwsArgumentError,
    );
  });

  test('account filter, initial balances and transfer-adjusted balances stay separate from reports', () async {
    final fixture = DashboardFixture();
    fixture.publish([]);
    expect(fixture.dashboard.currentBalanceCents, 58975);
    expect(fixture.dashboard.report.incomeCents, 0);
    expect(fixture.dashboard.report.expenseCents, 0);
    fixture.publish([
      movement('income', 10000, DateTime(2026, 11, 10), income: true),
      movement('closed', 25, DateTime(2026, 11, 10), account: 'b'),
    ]);
    expect(fixture.dashboard.report.expenseCents, 25);
    final lastSync = fixture.dashboard.lastServerUpdate;
    fixture.dashboard.selectAccount('b');
    expect(fixture.dashboard.currentBalanceCents, 0);
    expect(fixture.dashboard.report.incomeCents, 0);
    expect(fixture.dashboard.report.expenseCents, 25);
    expect(fixture.dashboard.lastServerUpdate, lastSync);
    fixture.dashboard.selectPeriod(DashboardPeriod.year);
    expect(fixture.dashboard.range.start, DateTime(2026));
    fixture.dashboard.selectPeriod(DashboardPeriod.sixMonths);
    expect(fixture.dashboard.range.start, DateTime(2026, 6));
    expect(fixture.dashboard.report.months.length, 6);
    fixture.dashboard.shift(-1);
    expect(fixture.dashboard.range.endExclusive, DateTime(2026, 11));
    fixture.dashboard.selectCustomRange(
      DateTime(2100, 12),
      DateTime(2100, 12, 31),
    );
    fixture.dashboard.selectPeriod(DashboardPeriod.month);
    expect(fixture.dashboard.canShift(1), isFalse);
    fixture.dashboard.selectCustomRange(DateTime(1900), DateTime(1900, 1, 1));
    fixture.dashboard.selectPeriod(DashboardPeriod.sixMonths);
    expect(fixture.dashboard.range.start, DateTime(1900));
    expect(fixture.accountsRepository.writes, 0);
    expect(fixture.movementsRepository.writes, 0);
    await fixture.dispose();
  });

  test('live edits/deletes, cache and failures update reports without inventing confirmed zero totals', () async {
    final fixture = DashboardFixture();
    expect(fixture.dashboard.canShowReport, isFalse);
    expect(fixture.dashboard.currentBalanceCents, isNull);
    fixture.movementsRepository.updates.addError(StateError('Sin acceso'));
    expect(fixture.dashboard.canShowReport, isFalse);
    fixture.publish([movement('expense', 1001, DateTime(2026, 11, 10))]);
    expect(fixture.dashboard.report.expenseCents, 1001);
    fixture.publish([movement('expense', 2025, DateTime(2026, 11, 10))]);
    expect(fixture.dashboard.report.expenseCents, 2025);
    fixture.publish([
      movement('expense', 2025, DateTime(2026, 11, 10)),
    ], cached: true);
    expect(fixture.dashboard.fromCache, isTrue);
    expect(fixture.dashboard.report.expenseCents, 2025);
    fixture.movementsRepository.updates.addError(StateError('Sin conexión'));
    expect(fixture.dashboard.canShowReport, isTrue);
    expect(fixture.dashboard.report.expenseCents, 2025);
    fixture.publish([]);
    expect(fixture.dashboard.report.expenseCents, 0);
    expect(fixture.dashboard.report.movementCount, 0);
    await fixture.dispose();
  });

  test('income trend groups actual income dates and follows the account and period filters', () async {
    final fixture = DashboardFixture();
    fixture.publish([
      movement('income-late', 1025, DateTime(2026, 11, 10), income: true),
      movement('income-same-day', 200, DateTime(2026, 11, 10), income: true),
      movement('income-early', 500, DateTime(2026, 11, 2), income: true),
      movement(
        'other-account',
        300,
        DateTime(2026, 11, 3),
        account: 'b',
        income: true,
      ),
      movement('expense', 100, DateTime(2026, 11, 10)),
      movement('old-income', 10000, DateTime(2026, 10, 10), income: true),
    ]);
    fixture.dashboard.selectAccount('a');
    final trend = fixture.dashboard.incomeTrend;
    expect(trend.totalCents, 1725);
    expect(trend.points.map((point) => point.cents), [0, 500, 1725, 1725]);
    expect(trend.points[1].date, DateTime(2026, 11, 2));
    expect(trend.points.last.date, DateTime(2026, 12));
    expect(() => trend.points.clear(), throwsUnsupportedError);
    fixture.dashboard.selectAccount('b');
    expect(fixture.dashboard.incomeTrend.totalCents, 300);
    expect(trend.totalCents, 1725);
    fixture.dashboard.selectPeriod(DashboardPeriod.sixMonths);
    fixture.dashboard.selectAccount('a');
    expect(fixture.dashboard.incomeTrend.totalCents, 11725);
    await fixture.dispose();
  });

  testWidgets(
    'dashboard filters by period and archived account and resolves catalog emojis',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = DashboardFixture();
      final catalogRepository = MemoryCatalogs();
      final catalog = CatalogsViewModel(
        repository: catalogRepository,
        role: UserRole.viewer,
      );
      const pets = MovementCategory(
        'pets',
        'Etiqueta anterior',
        MovementType.expense,
        '🐕',
      );
      fixture.publish([
        movement('income', 10000, DateTime(2026, 11, 5), income: true),
        movement('pets', 1025, DateTime(2026, 11, 10), category: pets),
        movement('old', 500, DateTime(2026, 10, 10)),
        movement(
          'closed-income',
          2000,
          DateTime(2026, 11, 10),
          account: 'b',
          income: true,
        ),
        movement('closed-expense', 500, DateTime(2026, 11, 10), account: 'b'),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          home: Scaffold(
            body: CatalogScope(
              model: catalog,
              child: DashboardScreen(
                model: fixture.dashboard,
                role: UserRole.viewer,
                profileFromCache: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final vertical = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Por categoría'),
        300,
        scrollable: vertical,
      );
      expect(find.text('Mascotas'), findsOneWidget);
      expect(find.text('🐾'), findsOneWidget);
      expect(fixture.dashboard.report.expenseCents, 1525);
      await tester.scrollUntilVisible(
        find.byType(DropdownButtonFormField<DashboardPeriod>),
        -300,
        scrollable: vertical,
      );
      await tester.tap(find.byType(DropdownButtonFormField<DashboardPeriod>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6 meses').last);
      await tester.pumpAndSettle();
      expect(fixture.dashboard.report.expenseCents, 2025);
      final accountFilter = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(accountFilter);
      await tester.tap(accountFilter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archivada · Cuenta anterior').last);
      await tester.pumpAndSettle();
      expect(fixture.dashboard.accountId, 'b');
      expect(fixture.dashboard.currentBalanceCents, 0);
      expect(fixture.dashboard.report.incomeCents, 2000);
      expect(fixture.dashboard.report.expenseCents, 500);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      catalog.dispose();
      await fixture.dispose();
      await catalogRepository.updates.close();
    },
  );

  testWidgets(
    'narrow large-text dashboard can display category bars and three-month chart without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = DashboardFixture();
      fixture.publish([
        movement('income', 10000, DateTime(2026, 11, 10), income: true),
        movement('expense', 1025, DateTime(2026, 11, 10)),
      ]);
      fixture.dashboard.selectCustomRange(
        DateTime(2026, 9, 1),
        DateTime(2026, 11, 30),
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
            body: DashboardScreen(
              model: fixture.dashboard,
              role: UserRole.viewer,
              profileFromCache: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final vertical = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Toca una barra para ver su importe.'),
        400,
        scrollable: vertical,
      );
      final chart = find.byWidgetPredicate(
        (widget) =>
            widget is ListView && widget.scrollDirection == Axis.horizontal,
      );
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      await tester.drag(chart, const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(find.byTooltip('nov 2026, ingresos: \$100.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await fixture.dispose();
    },
  );
}
