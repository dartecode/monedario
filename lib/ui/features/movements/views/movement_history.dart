import 'package:flutter/material.dart';

import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/views/account_identity.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/domain/models/transfer.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/movement_history.dart';
import 'package:monedario/ui/core/theme.dart';

String historyDateLabel(DateTime date) {
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

class MovementHistory extends StatelessWidget {
  const MovementHistory({
    super.key,
    required this.groups,
    required this.accounts,
    required this.canWrite,
    required this.onEdit,
    required this.onDelete,
    this.accountId,
    this.canManageTransfers = false,
    this.onEditTransfer,
    this.onDeleteTransfer,
  });
  final List<MovementDayGroup> groups;
  final List<BankAccount> accounts;
  final bool canWrite;
  final ValueChanged<Movement> onEdit;
  final ValueChanged<Movement> onDelete;
  final String? accountId;
  final bool canManageTransfers;
  final ValueChanged<BankTransfer>? onEditTransfer;
  final ValueChanged<BankTransfer>? onDeleteTransfer;

  @override
  Widget build(BuildContext context) {
    final catalogs = CatalogScope.maybeOf(context);
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final group in groups)
          Card.filled(
            margin: const EdgeInsets.only(bottom: 16),
            color: theme.colorScheme.surfaceContainerLowest,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text(
                        historyDateLabel(group.date),
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        '${group.netCents > 0 ? '+' : ''}${Usd.format(group.netCents)} USD',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (group.transfers.isNotEmpty)
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'Ingresos − gastos',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (final entry in group.entries)
                    if (entry.movement != null)
                      _row(
                        context,
                        entry.movement!,
                        catalogs?.category(entry.movement!.category) ??
                            entry.movement!.category,
                      )
                    else
                      _transferRow(context, entry.transfer!),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _transferRow(BuildContext context, BankTransfer transfer) {
    final source = accounts.where((a) => a.id == transfer.sourceId).firstOrNull;
    final destination = accounts
        .where((a) => a.id == transfer.destinationId)
        .firstOrNull;
    final theme = Theme.of(context);
    const color = AppColors.transfer;
    final sign = accountId == transfer.sourceId
        ? '-'
        : accountId == transfer.destinationId
        ? '+'
        : '↔ ';
    final editable =
        canManageTransfers &&
        source?.archived == false &&
        destination?.archived == false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.swap_horiz, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Transferencia', style: theme.textTheme.titleSmall),
                if (transfer.description.isNotEmpty) Text(transfer.description),
                if (source != null)
                  AccountIdentity(
                    account: source,
                    prefix: 'De: ',
                    size: 20,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  const Text('Origen no disponible'),
                const SizedBox(height: 4),
                if (destination != null)
                  AccountIdentity(
                    account: destination,
                    prefix: 'A: ',
                    size: 20,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  const Text('Destino no disponible'),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$sign${Usd.format(transfer.amountCents)}',
              textAlign: TextAlign.end,
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
          if (editable && onEditTransfer != null && onDeleteTransfer != null)
            PopupMenuButton<String>(
              tooltip: 'Opciones de la transferencia',
              onSelected: (action) => action == 'edit'
                  ? onEditTransfer!(transfer)
                  : onDeleteTransfer!(transfer),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Editar')),
                PopupMenuItem(value: 'delete', child: Text('Eliminar')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    Movement movement,
    MovementCategory category,
  ) {
    final income = movement.type == MovementType.income;
    final theme = Theme.of(context);
    final color = income ? AppColors.income : AppColors.expense;
    final account = accounts
        .where((account) => account.id == movement.accountId)
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(category.emoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(category.label, style: theme.textTheme.titleSmall),
                if (movement.description.isNotEmpty) Text(movement.description),
                if (account != null)
                  AccountIdentity(
                    account: account,
                    size: 20,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  const Text('Cuenta no disponible'),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '${income ? '+' : '-'}${Usd.format(movement.amountCents)}',
              textAlign: TextAlign.end,
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
          if (canWrite &&
              account?.archived == false &&
              movement.cardPaymentId == null)
            PopupMenuButton<String>(
              tooltip: 'Opciones del movimiento',
              onSelected: (action) =>
                  action == 'edit' ? onEdit(movement) : onDelete(movement),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Editar')),
                PopupMenuItem(value: 'delete', child: Text('Eliminar')),
              ],
            ),
        ],
      ),
    );
  }
}
