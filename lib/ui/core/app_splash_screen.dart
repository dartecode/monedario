import 'package:flutter/material.dart';

import 'app_logo.dart';
import 'theme.dart';

class AppSplashScreen extends StatelessWidget {
  const AppSplashScreen({super.key, this.error, this.onRetry});
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.brilliance,
    body: error == null
        ? const Stack(
            fit: StackFit.expand,
            children: [
              Center(child: AppLogo()),
              Positioned(
                left: 24,
                right: 24,
                bottom: 32,
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Iniciando Monedario',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppLogo(size: 96),
                      const SizedBox(height: 24),
                      Text(
                        'No se pudo iniciar Monedario',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(error!, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
  );
}
