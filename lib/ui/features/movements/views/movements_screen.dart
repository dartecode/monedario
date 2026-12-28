import 'package:flutter/material.dart';

import 'package:monedario/ui/core/safe_sheet.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/views/account_identity.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/transfer.dart';
import 'package:monedario/ui/features/transfers/views/transfer_form.dart';
import 'package:monedario/ui/features/transfers/view_models/transfers_view_model.dart';
import 'package:monedario/domain/models/movement.dart';

import 'movement_form.dart';
import 'movement_history.dart';
import '../view_models/movements_view_model.dart';
import '../view_models/history_view_model.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen({
    super.key,
    required this.accounts,
    required this.model,
    required this.transfersModel,
    required this.role,
    required this.canManageAccounts,
    required this.onBack,
    this.initialAccountId,
    this.embedded = false,
    this.filterRequest = 0,
  });

  final List<BankAccount> accounts;
  final MovementsViewModel model;
  final TransfersViewModel transfersModel;
  final UserRole role;
  final bool canManageAccounts;
  final VoidCallback onBack;
  final String? initialAccountId;
  final bool embedded;
  final int filterRequest;

  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends State<MovementsScreen> {
  MovementsViewModel get _model => widget.model;
  late final _history = HistoryViewModel(
    movements: _model,
    transfers: widget.transfersModel,
    accountId: widget.initialAccountId,
  );
  String? get _accountId => _history.accountId;
  bool get _canWrite => _model.canWrite && widget.canManageAccounts;
  bool get _canTransfer =>
      widget.transfersModel.canWrite && widget.canManageAccounts;

  @override
  void didUpdateWidget(covariant MovementsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterRequest != oldWidget.filterRequest) {
      _history.selectAccount(widget.initialAccountId);
    }
  }

  @override
  void dispose() {
    _history.dispose();
    super.dispose();
  }

  BankAccount? _account(String id) {
    for (final account in widget.accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  Future<void> _edit([Movement? movement]) async {
    final catalogs = CatalogScope.maybeOf(context);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) {
        final form = MovementForm(
          model: _model,
          accounts: widget.accounts,
          canWrite: () => _canWrite,
          movement: movement,
          initialAccountId: _account(_accountId ?? '')?.archived == false
              ? _accountId
              : null,
        );
        return catalogs == null
            ? form
            : CatalogScope(model: catalogs, child: form);
      },
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            movement == null
                ? 'Movimiento registrado y saldo actualizado.'
                : 'Movimiento y saldos actualizados.',
          ),
        ),
      );
    }
  }

  Future<void> _delete(Movement movement) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar movimiento?'),
        content: Text(
          'El saldo ${movement.type == MovementType.income ? 'bajará' : 'subirá'} ${Usd.format(movement.amountCents)}. '
          'Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_canWrite) return;
    final error = await _model.delete(movement.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Movimiento eliminado y saldo actualizado.'),
      ),
    );
  }

  Future<void> _registerMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeSheetBody(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_card_outlined),
              title: const Text('Nuevo movimiento'),
              enabled: _canWrite,
              onTap: () => Navigator.pop(context, 'movement'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Nueva transferencia'),
              enabled: _canTransfer,
              onTap: () => Navigator.pop(context, 'transfer'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'movement' && _canWrite) await _edit();
    if (action == 'transfer' && _canTransfer) await _editTransfer();
  }

  Future<void> _editTransfer([BankTransfer? transfer]) async {
    if (widget.accounts.where((a) => !a.archived).length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Necesitas al menos dos cuentas activas para transferir.',
          ),
        ),
      );
      return;
    }
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransferForm(
        model: widget.transfersModel,
        accounts: widget.accounts,
        canWrite: () => _canTransfer,
        transfer: transfer,
        initialSourceId: _account(_accountId ?? '')?.archived == false
            ? _accountId
            : null,
      ),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transferencia y saldos actualizados.')),
      );
    }
  }

  Future<void> _deleteTransfer(BankTransfer transfer) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar transferencia?'),
        content: Text(
          'La cuenta de destino devolverá ${Usd.format(transfer.amountCents)} a la cuenta de origen. '
          'Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || !_canTransfer) return;
    final error = await widget.transfersModel.delete(transfer.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ?? 'Transferencia eliminada y saldos actualizados.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _history,
    builder: (context, _) {
      final content = SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 104),
              children: [
                const PageHeading(
                  title: 'Tu actividad',
                  subtitle: 'Ingresos, gastos y transferencias',
                ),
                const SizedBox(height: 24),
                DropdownButtonFormField<String>(
                  key: ValueKey(_accountId ?? 'all-accounts'),
                  initialValue: _accountId ?? '',
                  isExpanded: true,
                  itemHeight: 56,
                  decoration: const InputDecoration(
                    labelText: 'Filtrar por cuenta',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Todas las cuentas'),
                    ),
                    for (final account in widget.accounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: AccountIdentity(
                          account: account,
                          prefix: account.archived ? 'Archivada · ' : '',
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      _history.selectAccount(value == '' ? null : value),
                ),
                const SizedBox(height: 24),
                if (_model.loading || widget.transfersModel.loading)
                  const Center(child: CircularProgressIndicator()),
                if (_model.error != null) ...[
                  Text(
                    _model.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: _model.retry,
                    child: const Text('Reintentar'),
                  ),
                ],
                if (widget.transfersModel.error != null) ...[
                  Text(
                    widget.transfersModel.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: widget.transfersModel.retry,
                    child: const Text('Reintentar transferencias'),
                  ),
                ],
                if (!_model.loading &&
                    !widget.transfersModel.loading &&
                    widget.transfersModel.error == null &&
                    _model.error == null &&
                    _history.groups.isEmpty) ...[
                  AppEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No hay movimientos',
                    message: switch (_accountId) {
                      String() => 'Elige "Todas las cuentas" para ver el historial completo.',
                      null when !widget.accounts.any((a) => !a.archived) => 'Para registrar ingresos y gastos necesitas una cuenta activa.',
                      null when _canWrite =>
                        'Pulsa + para registrar un ingreso o un gasto.',
                      null => null,
                    },
                  ),
                ],
                MovementHistory(
                  groups: _history.groups,
                  accounts: widget.accounts,
                  canWrite: _canWrite,
                  onEdit: _edit,
                  onDelete: _delete,
                  accountId: _accountId,
                  canManageTransfers: _canTransfer,
                  onEditTransfer: _editTransfer,
                  onDeleteTransfer: _deleteTransfer,
                ),
                if (_model.busy || widget.transfersModel.busy)
                  const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      );
      if (widget.embedded) return content;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) widget.onBack();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: widget.onBack),
            title: const Text('Movimientos'),
          ),
          floatingActionButton:
              (_canWrite || _canTransfer) &&
                  widget.accounts.any((a) => !a.archived)
              ? FloatingActionButton(
                  onPressed: _registerMenu,
                  tooltip: 'Registrar',
                  child: const Icon(Icons.add),
                )
              : null,
          body: content,
        ),
      );
    },
  );
}
