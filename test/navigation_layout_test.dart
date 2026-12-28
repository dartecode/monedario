import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/app.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';
import 'package:monedario/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/ui/features/catalogs/views/catalogs_screen.dart';
import 'package:monedario/ui/features/catalogs/view_models/catalogs_view_model.dart';
import 'package:monedario/ui/features/movements/views/movement_form.dart';
import 'package:monedario/ui/features/movements/view_models/movements_view_model.dart';
import 'package:monedario/ui/features/transfers/views/transfer_form.dart';
import 'package:monedario/ui/features/transfers/view_models/transfers_view_model.dart';
import 'package:monedario/ui/features/dashboard/view_models/dashboard_view_model.dart';

import 'support/memory_credit_cards.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_card_payments.dart';

import 'catalogs_test.dart'
    show
        MemoryAccounts,
        MemoryCatalogs,
        MemoryMovements,
        MemoryTransfers,
        account;

void configureView(
  WidgetTester tester, {
  Size size = const Size(375, 812),
  double bottom = 48,
  double left = 0,
  double right = 0,
  double top = 24,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(
    top: top,
    bottom: bottom,
    left: left,
    right: right,
  );
  tester.view.viewPadding = FakeViewPadding(
    top: top,
    bottom: bottom,
    left: left,
    right: right,
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  addTearDown(tester.view.resetViewInsets);
}

class HouseholdAccounts extends MemoryAccounts {
  @override
  Stream<AccountsSnapshot> watch() => Stream.value(
    AccountsSnapshot(
      accounts: [
        account,
        const BankAccount(
          id: 'secondary',
          name: 'Cuenta secundaria',
          initialBalanceCents: 25000,
          balanceCents: 25000,
          archived: false,
        ),
        const BankAccount(
          id: 'archived',
          name: 'Archivada',
          initialBalanceCents: 50000,
          balanceCents: 50000,
          archived: true,
        ),
      ],
      fromCache: false,
    ),
  );
}

Widget app(
  MemoryCatalogs catalogs, {
  UserRole role = UserRole.admin,
  MemoryAccounts? accounts,
}) => MaterialApp(
  theme: monedarioTheme,
  home: AccountsScreen(
    role: role,
    profileFromCache: false,
    onSignOut: () {},
    accountsRepository: accounts ?? MemoryAccounts(),
    catalogsRepository: catalogs,
    movementsRepository: MemoryMovements(),
    transfersRepository: MemoryTransfers(),
    creditCardsRepository: MemoryCreditCards(),
    cardPurchasesRepository: MemoryCardPurchases(),
    cardPaymentsRepository: MemoryCardPayments(),
  ),
);

Finder destination(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  for (final role in UserRole.values) {
    testWidgets(
      'home links open separate modules and summary filters persist for ${role.name}',
      (tester) async {
        configureView(tester);
        final catalogs = MemoryCatalogs();
        await tester.pumpWidget(
          app(catalogs, role: role, accounts: HouseholdAccounts()),
        );
        await tester.pumpAndSettle();
        expect(find.text('Saldo actual del hogar · USD'), findsOneWidget);
        expect(find.text('\$350.00'), findsOneWidget);
        expect(find.text('Ver cuentas'), findsOneWidget);
        expect(find.text('Ver movimientos'), findsOneWidget);
        expect(find.text('Ver resumen'), findsOneWidget);
        expect(
          find.byType(DropdownButtonFormField<DashboardPeriod>),
          findsNothing,
        );
        expect(find.text('Por categoría'), findsNothing);

        await tester.tap(find.text('Ver cuentas'));
        await tester.pumpAndSettle();
        expect(find.text('Tus cuentas'), findsOneWidget);
        await tester.tap(destination('Inicio'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ver movimientos'));
        await tester.pumpAndSettle();
        expect(find.text('Tu actividad'), findsOneWidget);
        await tester.tap(destination('Inicio'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ver resumen'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          3,
        );
        expect(find.text('Tu resumen'), findsOneWidget);
        expect(find.text('Saldo actual del hogar · USD'), findsNothing);
        final periodFilter = find.byType(
          DropdownButtonFormField<DashboardPeriod>,
        );
        await tester.tap(periodFilter);
        await tester.pumpAndSettle();
        await tester.tap(find.text('6 meses').last);
        await tester.pumpAndSettle();
        final accountFilter = find.byType(DropdownButtonFormField<String>);
        await tester.tap(accountFilter);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cuenta secundaria').last);
        await tester.pumpAndSettle();
        await tester.tap(destination('Inicio'));
        await tester.pumpAndSettle();
        expect(find.text('\$350.00'), findsOneWidget);
        expect(find.text('Por categoría'), findsNothing);
        await tester.tap(destination('Resumen'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DropdownButtonFormField<DashboardPeriod>>(periodFilter)
              .initialValue,
          DashboardPeriod.sixMonths,
        );
        expect(
          tester
              .widget<DropdownButtonFormField<String>>(accountFilter)
              .initialValue,
          'secondary',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await catalogs.updates.close();
      },
    );

    testWidgets(
      'profile contains account identity and sign out for ${role.name}',
      (tester) async {
        configureView(tester);
        final catalogs = MemoryCatalogs();
        var signedOut = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: monedarioTheme,
            home: AccountsScreen(
              role: role,
              profileFromCache: false,
              displayName: 'Dario',
              email: 'dario@example.com',
              onSignOut: () => signedOut = true,
              accountsRepository: MemoryAccounts(),
              catalogsRepository: catalogs,
              movementsRepository: MemoryMovements(),
              transfersRepository: MemoryTransfers(),
              creditCardsRepository: MemoryCreditCards(),
              cardPurchasesRepository: MemoryCardPurchases(),
              cardPaymentsRepository: MemoryCardPayments(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.logout), findsNothing);
        expect(find.text('Cerrar sesión'), findsNothing);
        await tester.tap(destination('Mi perfil'));
        await tester.pumpAndSettle();
        expect(find.text('Dario'), findsOneWidget);
        expect(find.text('dario@example.com'), findsOneWidget);
        expect(find.bySemanticsLabel('Foto de perfil'), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsNothing);
        await tester.tap(find.text('Cerrar sesión'));
        expect(signedOut, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await catalogs.updates.close();
      },
    );
  }
  for (final configuration in [
    (
      name: 'three-button navigation',
      size: const Size(375, 812),
      bottom: 48.0,
      left: 0.0,
      right: 0.0,
      top: 24.0,
    ),
    (
      name: 'gesture navigation',
      size: const Size(375, 812),
      bottom: 24.0,
      left: 0.0,
      right: 0.0,
      top: 24.0,
    ),
    (
      name: 'landscape with cutout',
      size: const Size(844, 390),
      bottom: 24.0,
      left: 44.0,
      right: 24.0,
      top: 0.0,
    ),
  ]) {
    testWidgets(
      'navigation and register menu avoid system areas: ${configuration.name}',
      (tester) async {
        configureView(
          tester,
          size: configuration.size,
          bottom: configuration.bottom,
          left: configuration.left,
          right: configuration.right,
          top: configuration.top,
        );
        final catalogs = MemoryCatalogs();
        await tester.pumpWidget(app(catalogs));
        await tester.pumpAndSettle();
        final safeBottom = configuration.size.height - configuration.bottom;
        for (final label in [
          'Inicio',
          'Cuentas',
          'Movimientos',
          'Resumen',
          'Catálogos',
          'Mi perfil',
        ]) {
          final rect = tester.getRect(destination(label));
          expect(rect.bottom, lessThanOrEqualTo(safeBottom));
          expect(rect.left, greaterThanOrEqualTo(configuration.left));
          expect(
            rect.right,
            lessThanOrEqualTo(configuration.size.width - configuration.right),
          );
        }
        final navigationTop = tester.getTopLeft(find.byType(NavigationBar)).dy;
        expect(
          tester.getBottomLeft(find.byType(FloatingActionButton)).dy,
          lessThan(navigationTop),
        );
        await tester.tap(find.byTooltip('Registrar'));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text('Nueva transferencia')).bottom,
          lessThan(safeBottom),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await catalogs.updates.close();
      },
    );
  }

  testWidgets(
    'modules retain filters and catalog tabs; system back returns to Inicio',
    (tester) async {
      configureView(tester);
      final catalogs = MemoryCatalogs();
      await tester.pumpWidget(app(catalogs));
      await tester.pumpAndSettle();
      await tester.tap(destination('Cuentas'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Ver movimientos'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver movimientos'));
      await tester.pumpAndSettle();
      final filter = find.byType(DropdownButtonFormField<String>);
      expect(
        tester.widget<DropdownButtonFormField<String>>(filter).initialValue,
        account.id,
      );
      await tester.tap(filter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todas las cuentas').last);
      await tester.pumpAndSettle();
      await tester.tap(destination('Inicio'));
      await tester.pumpAndSettle();
      await tester.tap(destination('Movimientos'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButtonFormField<String>>(filter).initialValue,
        '',
      );
      // Opening the same account again must override a manually changed filter.
      await tester.tap(destination('Cuentas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver movimientos'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButtonFormField<String>>(filter).initialValue,
        account.id,
      );
      await tester.tap(destination('Catálogos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Categorías'));
      await tester.pumpAndSettle();
      await tester.tap(destination('Inicio'));
      await tester.pumpAndSettle();
      await tester.tap(destination('Catálogos'));
      await tester.pumpAndSettle();
      expect(find.text('Agregar categoría'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(Scaffold), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await catalogs.updates.close();
    },
  );

  for (final kind in ['account', 'movement', 'transfer', 'category']) {
    testWidgets(
      '$kind form keeps actions reachable above system buttons and keyboard',
      (tester) async {
        configureView(tester);
        final catalogsRepository = MemoryCatalogs();
        final accountsModel = AccountsViewModel(
          repository: MemoryAccounts(),
          role: UserRole.admin,
        );
        final movementsModel = MovementsViewModel(
          repository: MemoryMovements(),
          role: UserRole.admin,
        );
        final transfersModel = TransfersViewModel(
          repository: MemoryTransfers(),
          role: UserRole.admin,
        );
        final catalogsModel = CatalogsViewModel(
          repository: catalogsRepository,
          role: UserRole.admin,
        );
        const first = BankAccount(
          id: 'pichincha',
          name: 'Ahorros Pichincha',
          initialBalanceCents: 10000,
          balanceCents: 10000,
          archived: false,
          bank: Bank.pichincha,
        );
        const second = BankAccount(
          id: 'other',
          name: 'Corriente',
          initialBalanceCents: 0,
          balanceCents: 0,
          archived: false,
        );
        final form = switch (kind) {
          'account' => AccountForm(model: accountsModel),
          'movement' => MovementForm(
            model: movementsModel,
            accounts: const [first],
            canWrite: () => true,
          ),
          'transfer' => TransferForm(
            model: transfersModel,
            accounts: const [first, second],
            canWrite: () => true,
          ),
          _ => CatalogEntryForm(
            model: catalogsModel,
            isBank: false,
            canManage: () => true,
          ),
        };
        await tester.pumpWidget(
          MaterialApp(
            theme: monedarioTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    builder: (_) => form,
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        if (kind == 'movement' || kind == 'transfer') {
          final selector = find.byType(DropdownButtonFormField<String>).first;
          await tester.tap(selector);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Ahorros Pichincha').last);
          await tester.pumpAndSettle();
          final image = tester.widget<Image>(
            find.descendant(of: selector, matching: find.byType(Image)),
          );
          expect(
            (image.image as AssetImage).assetName,
            Bank.pichincha.logoAsset,
          );
        }
        final cancel = find.text('Cancelar');
        final position = Scrollable.of(tester.element(cancel)).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.getRect(cancel).bottom, lessThan(812 - 48));
        await tester.showKeyboard(find.byType(TextFormField).first);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        tester.view.padding = const FakeViewPadding(top: 24);
        await tester.pumpAndSettle();
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.getRect(cancel).bottom, lessThan(812 - 300));
        expect(
          tester.getRect(find.byType(FilledButton)).bottom,
          lessThan(812 - 300),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        accountsModel.dispose();
        movementsModel.dispose();
        transfersModel.dispose();
        catalogsModel.dispose();
        await catalogsRepository.updates.close();
      },
    );
  }
}
