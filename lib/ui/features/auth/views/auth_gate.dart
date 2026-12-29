import 'package:flutter/material.dart';
import 'package:monedario/app_dependencies.dart';
import 'package:monedario/ui/core/app_logo.dart';
import 'package:monedario/ui/core/app_splash_screen.dart';
import 'package:monedario/ui/features/accounts/views/accounts_screen.dart';

import '../view_models/auth_view_model.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.model, required this.dependencies});
  final AuthViewModel model;
  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final state = model.state;
      final user = state.user;
      if (state.status == AuthStatus.loading) {
        return const AppSplashScreen();
      }
      if (state.status == AuthStatus.authorized && user != null) {
        return AccountsScreen(
          key: ValueKey('${user.id}:${state.role!.name}'),
          role: state.role!,
          profileFromCache: state.fromCache,
          onSignOut: state.busy ? null : model.signOut,
          sessionError: state.error,
          displayName: user.displayName,
          email: user.email,
          photoUrl: user.photoUrl,
          accountsRepository: dependencies.accounts,
          catalogsRepository: dependencies.catalogs,
          movementsRepository: dependencies.movements,
          recurringRepository: dependencies.recurring,
          transfersRepository: dependencies.transfers,
          creditCardsRepository: dependencies.creditCards,
          cardPurchasesRepository: dependencies.cardPurchases,
          cardPaymentsRepository: dependencies.cardPayments,
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Monedario')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    switch (state.status) {
                      AuthStatus.loading => const CircularProgressIndicator(),
                      AuthStatus.signedOut => Column(
                        children: [
                          const AppLogo(size: 96),
                          const SizedBox(height: 24),
                          Text(
                            'Finanzas del hogar',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Usa la cuenta de Google autorizada para tu hogar.',
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: state.busy ? null : model.signIn,
                            icon: const Icon(Icons.login),
                            label: const Text('Ingresar con Google'),
                          ),
                        ],
                      ),
                      AuthStatus.unauthorized => const Column(
                        children: [
                          Icon(Icons.lock_outline, size: 56),
                          SizedBox(height: 16),
                          Text('Cuenta no autorizada'),
                          Text('Cierra sesión y elige una cuenta autorizada.'),
                        ],
                      ),
                      AuthStatus.pending => Column(
                        children: [
                          const Icon(Icons.hourglass_empty, size: 56),
                          const SizedBox(height: 16),
                          const Text('Acceso pendiente de autorización'),
                          const SizedBox(height: 8),
                          Text(user?.email ?? ''),
                          const Text(
                            'Comparte este identificador con quien administra el acceso en Firestore.',
                          ),
                          SelectableText(user?.id ?? ''),
                          if (state.fromCache)
                            const Text(
                              'Ves los datos guardados en este dispositivo. Falta la verificación del servidor.',
                            ),
                        ],
                      ),
                      AuthStatus.failed => TextButton(
                        onPressed: model.retry,
                        child: const Text('Reintentar'),
                      ),
                      AuthStatus.authorized => const SizedBox.shrink(),
                    },
                    if (state.busy) ...[
                      const SizedBox(height: 24),
                      const LinearProgressIndicator(),
                    ],
                    if (state.error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        state.error!,
                        semanticsLabel: 'Error: ${state.error}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (user != null) ...[
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: state.busy ? null : model.signOut,
                        icon: const Icon(Icons.logout),
                        label: const Text('Cerrar sesión'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
