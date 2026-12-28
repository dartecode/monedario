import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/app_dependencies.dart';
import 'package:monedario/main.dart';
import 'package:monedario/ui/core/app_logo.dart';
import 'package:monedario/ui/core/app_splash_screen.dart';
import 'package:monedario/ui/core/theme.dart';

import 'auth_view_model_test.dart' show MemoryAuthRepository;
import 'catalogs_test.dart'
    show MemoryAccounts, MemoryCatalogs, MemoryMovements, MemoryTransfers;
import 'support/memory_credit_cards.dart';
import 'support/memory_card_purchases.dart';
import 'support/memory_card_payments.dart';

void main() {
  testWidgets(
    'startup keeps the branded splash through initialization and session loading, then opens sign-in',
    (tester) async {
      final initialization = Completer<AppDependencies>();
      final auth = MemoryAuthRepository();
      final catalogs = MemoryCatalogs();
      final cards = MemoryCreditCards();
      await tester.pumpWidget(
        FirebaseBootstrap(initialize: () => initialization.future),
      );
      await tester.pump();
      expect(find.byType(AppSplashScreen), findsOneWidget);
      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Ingresar con Google'), findsNothing);

      initialization.complete(
        AppDependencies(
          auth: auth,
          accounts: MemoryAccounts(),
          catalogs: catalogs,
          movements: MemoryMovements(),
          transfers: MemoryTransfers(),
          creditCards: cards,
          cardPurchases: MemoryCardPurchases(),
          cardPayments: MemoryCardPayments(),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(AppSplashScreen), findsOneWidget);
      auth.users.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(AppSplashScreen), findsNothing);
      expect(find.text('Ingresar con Google'), findsOneWidget);
      expect(find.byType(AppLogo), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await auth.close();
      await catalogs.updates.close();
      await cards.updates.close();
    },
  );

  testWidgets(
    'startup failure exposes retry and restores the splash while a new attempt runs',
    (tester) async {
      final first = Completer<AppDependencies>();
      final second = Completer<AppDependencies>();
      var attempts = 0;
      await tester.pumpWidget(
        FirebaseBootstrap(
          initialize: () => ++attempts == 1 ? first.future : second.future,
        ),
      );
      first.completeError(StateError('Offline'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo conectar con Firebase.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      await tester.pump();
      expect(attempts, 2);
      expect(find.text('Reintentar'), findsNothing);
      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'startup error actions remain reachable with large text in a short viewport',
    (tester) async {
      tester.view.physicalSize = const Size(375, 250);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: monedarioTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: AppSplashScreen(
            error: 'No se pudo conectar con Firebase.',
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Reintentar'), 160);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reintentar'));
      expect(retried, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
