import 'package:flutter/material.dart';

import 'package:monedario/ui/features/dues/view_models/dues_view_model.dart';

import 'package:monedario/ui/features/movements/views/movement_form.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/ui/features/accounts/view_models/accounts_view_model.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.model,
    required this.profileFromCache,
    required this.onOpenAccounts,
    required this.onOpenMovements,
    required this.onOpenSummary,
    this.sessionError,
    this.onOpenRecurring,
    this.dues,
    this.onOpenDues,
  });

  final AccountsViewModel model;
  final bool profileFromCache;
  final VoidCallback onOpenAccounts;
  final VoidCallback onOpenMovements;
  final VoidCallback onOpenSummary;
  final String? sessionError;
  final DuesViewModel? dues;
  final VoidCallback? onOpenDues;
  final VoidCallback? onOpenRecurring;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          key: const PageStorageKey('home'),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 104),
          children: [
            BalanceCard(
              label: 'Saldo actual del hogar · USD',
              value:
                  model.loading ||
                      (model.error != null && model.accounts.isEmpty)
                  ? '—'
                  : Usd.format(model.totalCents),
              caption: 'Suma de las cuentas activas',
            ),
            if (model.loading) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ] else ...[
              const SizedBox(height: 16),
              SyncStatus(
                local: profileFromCache || model.fromCache,
                label: _syncLabel(),
              ),
            ],
            if (model.error != null) ...[
              const SizedBox(height: 16),
              Text(
                model.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: model.retry,
                  child: const Text('Reintentar'),
                ),
              ),
            ],
            if (sessionError != null) ...[
              const SizedBox(height: 16),
              Text(
                sessionError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 32),
            _HomeLink(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Ver cuentas',
              subtitle: 'Saldo e historial de cada cuenta',
              onTap: onOpenAccounts,
            ),
            const SizedBox(height: 12),
            _HomeLink(
              icon: Icons.receipt_long_outlined,
              title: 'Ver movimientos',
              subtitle: 'Ingresos, gastos y transferencias',
              onTap: onOpenMovements,
            ),
            const SizedBox(height: 12),
            if (dues case final vm?) ...[
              _HomeLink(
                icon: Icons.calendar_month_outlined,
                title: 'Vencimientos',
                subtitle: _preview(vm),
                onTap: onOpenDues!,
              ),
              const SizedBox(height: 12),
            ],
            if (onOpenRecurring != null) ...[
              _HomeLink(
                icon: Icons.event_repeat_outlined,
                title: 'Gastos recurrentes',
                subtitle: 'Gestionar gastos y frecuencias',
                onTap: onOpenRecurring!,
              ),
              const SizedBox(height: 12),
            ],
            _HomeLink(
              icon: Icons.pie_chart_outline_rounded,
              title: 'Ver resumen',
              subtitle: 'Ingresos y gastos por categoría',
              onTap: onOpenSummary,
            ),
          ],
        ),
      ),
    ),
  );

  String _preview(DuesViewModel vm) {
    if (vm.error != null) return 'No se pudieron cargar los pagos.';
    if (vm.loading) return 'Consultando pagos…';
    final dues = vm.overview;
    if (dues.isEmpty) return 'Sin pagos pendientes';
    final lateCount = dues.where((d) => d.date.isBefore(vm.today)).length;
    final next = dues.where((d) => !d.date.isBefore(vm.today)).firstOrNull;
    return [
      if (lateCount > 0) 'Vencidos: $lateCount',
      if (next != null) '${next.title} · ${movementDateLabel(next.date)}',
    ].join('\n');
  }

  String _syncLabel() {
    if (profileFromCache || model.fromCache) {
      return 'Datos del dispositivo. Sincronización pendiente.';
    }
    final date = model.lastServerUpdate;
    if (date == null) return 'Esperando confirmación del servidor.';
    final time =
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return 'Sincronizado · ${date.day}/${date.month}/${date.year} $time';
  }
}

class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card.filled(
    child: ListTile(
      leading: IconBadge(icon: icon),
      title: Text(title),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );
}
