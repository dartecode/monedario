import 'package:flutter/material.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/recurring_expense.dart';
import 'package:monedario/ui/core/catalog_scope.dart';

import '../../accounts/view_models/accounts_view_model.dart';
import '../../movements/views/movement_form.dart';
import '../view_models/recurring_view_model.dart';
import 'recurring_form.dart';

Future<void> showRecurringForm(
  BuildContext context,
  RecurringViewModel model,
  AccountsViewModel accounts, [
  ExpenseDue? due,
]) async {
  if (due != null && accounts.active.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Crea una cuenta bancaria activa para pagar.'),
      ),
    );
    return;
  }
  final catalogs = CatalogScope.maybeOf(context)!;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => CatalogScope(
      model: catalogs,
      child: due == null
          ? RecurringForm(model: model)
          : MovementForm(
              model: model.movements,
              accounts: accounts.active,
              due: due,
              canWrite: () => model.canWrite && model.isPending(due),
            ),
    ),
  );
  if (context.mounted && saved == true) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          due == null
              ? 'Recurrencia guardada.'
              : 'Pago registrado y saldo actualizado.',
        ),
      ),
    );
  }
}

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({
    super.key,
    required this.model,
    required this.accounts,
    required this.onBack,
  });
  final RecurringViewModel model;
  final VoidCallback onBack;
  final AccountsViewModel accounts;

  Future<void> _change(
    BuildContext context,
    RecurringExpense item,
    SeriesStatus status,
  ) async {
    if (status == SeriesStatus.ended) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('¿Finalizar ${item.name}?'),
          content: const Text(
            'Se quitarán todos los pendientes y avisos de este gasto. Los pagos registrados se conservarán. Esta acción es definitiva.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Finalizar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    final error = await model.change(item, status);
    if (context.mounted && error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = CatalogScope.maybeOf(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([model, model.movements, accounts]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final visible = model.items.where(
          (s) => s.status != SeriesStatus.ended,
        );
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: onBack),
            title: const Text('Gastos recurrentes'),
          ),
          floatingActionButton: model.canWrite
              ? FloatingActionButton.extended(
                  onPressed: () => showRecurringForm(context, model, accounts),
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo gasto'),
                )
              : null,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
                  children: [
                    if (model.loading || model.movements.loading)
                      const LinearProgressIndicator()
                    else if (model.error != null ||
                        model.movements.error != null) ...[
                      Text(model.error ?? model.movements.error!),
                      TextButton(
                        onPressed: () {
                          model.retry();
                          model.movements.retry();
                        },
                        child: const Text('Reintentar'),
                      ),
                    ] else ...[
                      if (model.cached || model.movements.fromCache)
                        const Text(
                          'Datos del dispositivo · Sincronización pendiente',
                        ),
                      Text('Por pagar', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      if (model.pending.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            visible.isEmpty
                                ? 'Organiza los pagos de internet, luz, agua o transporte.'
                                : 'Sin vencimientos pendientes.',
                          ),
                        ),
                      for (final due in model.pending)
                        Builder(
                          builder: (context) {
                            final item = due.series;
                            final overdue = due.date.isBefore(model.today);
                            final label = overdue
                                ? 'Vencido'
                                : due.date == model.today
                                ? 'Hoy'
                                : 'Vence';
                            return Card.filled(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${catalogs.category(item.category).emoji}  ${item.name}',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    Text(
                                      '$label · ${movementDateLabel(due.date)}',
                                      style: TextStyle(
                                        color: overdue
                                            ? theme.colorScheme.error
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.amountCents == null
                                                ? 'Importe variable'
                                                : Usd.format(item.amountCents!),
                                            style: theme.textTheme.titleMedium,
                                          ),
                                        ),
                                        if (model.canWrite)
                                          FilledButton.tonal(
                                            onPressed: () => showRecurringForm(
                                              context,
                                              model,
                                              accounts,
                                              due,
                                            ),
                                            child: const Text('Pagar'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      if (visible.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text('Recurrencias', style: theme.textTheme.titleLarge),
                        for (final item in visible)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(item.name),
                            subtitle: Text(
                              '${item.frequency.label} · ${catalogs.category(item.category).label}${item.status == SeriesStatus.paused ? ' · En pausa' : ''}',
                            ),
                            trailing: model.canWrite
                                ? PopupMenuButton<SeriesStatus>(
                                    onSelected: (v) =>
                                        _change(context, item, v),
                                    itemBuilder: (_) => [
                                      if (item.status == SeriesStatus.active)
                                        const PopupMenuItem(
                                          value: SeriesStatus.paused,
                                          child: Text('Pausar'),
                                        )
                                      else
                                        const PopupMenuItem(
                                          value: SeriesStatus.active,
                                          child: Text('Reanudar'),
                                        ),
                                      const PopupMenuItem(
                                        value: SeriesStatus.ended,
                                        child: Text('Finalizar'),
                                      ),
                                    ],
                                  )
                                : null,
                          ),
                        if (visible.any((s) => s.status == SeriesStatus.paused))
                          const Text(
                            'Al reanudar aparecerán todos los vencimientos sin pagar, incluidos los de la pausa.',
                          ),
                      ],
                      ReminderSettings(model: model),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class ReminderSettings extends StatelessWidget {
  const ReminderSettings({super.key, required this.model});
  final RecurringViewModel model;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (model.supportsReminders) ...[
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Permitir avisos en este dispositivo'),
          subtitle: const Text(
            'Gastos recurrentes, tarjetas y créditos. 7, 3 y 1 día antes, a las 20:00 de Ecuador continental.',
          ),
          onTap: () async {
            final message = await model.enable();
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
            }
          },
        ),
        if (model.reminderError != null) Text(model.reminderError!),
      ],
    ],
  );
}
