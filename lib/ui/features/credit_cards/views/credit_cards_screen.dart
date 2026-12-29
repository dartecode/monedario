import 'package:flutter/material.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/card_payment.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/finance_widgets.dart';

import '../view_models/credit_cards_view_model.dart';
import 'credit_card_form.dart';
import 'card_purchase_form.dart';
import 'card_payment_form.dart';

Future<void> showCardPayment(
  BuildContext context,
  CreditCardsViewModel model,
  CreditCard card, {
  DateTime? period,
}) async {
  final catalogs = CatalogScope.maybeOf(context);
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) {
      final form = CardPaymentForm(
        model: model,
        card: card,
        initialPeriod: period,
      );
      return catalogs == null
          ? form
          : CatalogScope(model: catalogs, child: form);
    },
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pago confirmado. Saldo, deuda y cuotas actualizados.'),
      ),
    );
  }
}

class CreditCardsScreen extends StatelessWidget {
  const CreditCardsScreen({
    super.key,
    required this.model,
    this.embedded = false,
    this.reminderSettings,
  });
  final CreditCardsViewModel model;
  final bool embedded;
  final Widget? reminderSettings;

  Future<void> _cancelPayment(BuildContext context, CardPayment payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Anular pago?'),
        content: Text(
          'La cuenta recuperará ${Usd.format(payment.totalCents)}. Las cuotas quedarán pendientes y el pago dejará de contar como gasto.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Anular pago'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final error = await model.cancelPayment(payment);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Pago anulado. Saldos y cuotas restaurados.'),
        ),
      );
    }
  }

  Future<void> _purchase(
    BuildContext context,
    CreditCard card, [
    CardPurchase? purchase,
  ]) async {
    final catalogs = CatalogScope.maybeOf(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) {
        final form = CardPurchaseForm(
          model: model,
          card: card,
          purchase: purchase,
        );
        return catalogs == null
            ? form
            : CatalogScope(model: catalogs, child: form);
      },
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            purchase == null
                ? 'Compra registrada. Tus saldos bancarios no cambiaron.'
                : 'Compra actualizada. Deuda y cuotas recalculadas.',
          ),
        ),
      );
    }
  }

  Future<void> _deletePurchase(
    BuildContext context,
    CardPurchase purchase,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar compra?'),
        content: Text(
          'Eliminarás "${purchase.description}" y sus cuotas pendientes. '
          'La deuda bajará ${Usd.format(purchase.remainingCents)}. '
          'Tus saldos bancarios no cambiarán.',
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
    if (confirmed != true || !context.mounted) return;
    final error = await model.deletePurchase(purchase);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error ?? 'Compra eliminada. Deuda y cuotas recalculadas.',
          ),
        ),
      );
    }
  }

  Future<void> _edit(
    BuildContext context, {
    CreditCard? card,
    bool storeCredit = false,
  }) async {
    final saved = await showModalBottomSheet<CreditCard>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          CreditCardForm(model: model, card: card, storeCredit: storeCredit),
    );
    if (saved == null || !context.mounted) return;
    if (card == null && saved.isStoreCredit) {
      await _purchase(context, saved);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved.isStoreCredit
              ? 'Crédito actualizado.'
              : card == null
              ? 'Tarjeta creada.'
              : 'Tarjeta actualizada.',
        ),
      ),
    );
  }

  Future<void> _archive(BuildContext context, CreditCard card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          card.isStoreCredit ? '¿Archivar crédito?' : '¿Archivar tarjeta?',
        ),
        content: Text(
          'Ya no podrás registrar operaciones en ${card.name}. Podrás consultar el historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final error = await model.archive(card.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error ??
                (card.isStoreCredit
                    ? 'Crédito archivado.'
                    : 'Tarjeta archivada.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final content = SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              key: const PageStorageKey('credit-cards'),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 104),
              children: [
                const PageHeading(
                  title: 'Tus tarjetas y créditos',
                  subtitle: 'Compras, cuotas y vencimientos',
                ),
                const SizedBox(height: 24),
                BalanceCard(
                  label: 'Deuda pendiente · USD',
                  value: model.totalDebtCents == null
                      ? '—'
                      : Usd.format(model.totalDebtCents!),
                  caption:
                      'La deuda no reduce tu saldo bancario hasta que pagas.',
                ),
                if (model.loading) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
                if (model.role == UserRole.viewer) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Solo el administrador puede modificar las tarjetas y los créditos.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (model.error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    model.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: model.retry,
                      child: const Text('Reintentar'),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                if (model.canWrite) ...[
                  FilledButton.icon(
                    onPressed: () => _edit(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar tarjeta'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _edit(context, storeCredit: true),
                    icon: const Icon(Icons.storefront_outlined),
                    label: const Text('Agregar crédito de almacén'),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!model.loading &&
                    model.error == null &&
                    model.active.isEmpty)
                  AppEmptyState(
                    icon: Icons.credit_card_rounded,
                    title: 'No hay tarjetas ni créditos activos',
                    message: model.role == UserRole.admin
                        ? 'Agrega una tarjeta o un crédito de almacén para registrar tus compras en cuotas.'
                        : 'El administrador puede agregar una tarjeta o un crédito.',
                  ),
                for (final card in model.active) _card(context, card),
                if (model.archived.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  ExpansionTile(
                    key: const PageStorageKey('archived-credit-cards'),
                    tilePadding: EdgeInsets.zero,
                    title: Text('Archivo (${model.archived.length})'),
                    children: [
                      for (final card in model.archived) _card(context, card),
                    ],
                  ),
                ],
                ?reminderSettings,
                if (model.busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      );
      if (embedded) return content;
      return Scaffold(
        appBar: AppBar(title: const Text('Tarjetas y créditos')),
        body: content,
      );
    },
  );

  Widget _cardActions(BuildContext context, CreditCard card) {
    final purchase = OutlinedButton.icon(
      onPressed: () => _purchase(context, card),
      icon: const Icon(Icons.add_shopping_cart_outlined),
      label: const Text('Registrar compra'),
    );
    if (!model.canPay || model.periodsFor(card.id).isEmpty) {
      return SizedBox(width: double.infinity, child: purchase);
    }

    final payment = FilledButton.icon(
      onPressed: () => showCardPayment(context, model, card),
      icon: const Icon(Icons.payments_outlined),
      label: Text(card.isStoreCredit ? 'Pagar cuotas' : 'Pagar período'),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 400 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [purchase, payment],
          );
        }
        return Row(
          spacing: 12,
          children: [
            Expanded(child: purchase),
            Expanded(child: payment),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, CreditCard card) {
    final theme = Theme.of(context);
    final cycle = card.isStoreCredit ? null : model.cycleFor(card);
    final due = cycle?.dueDate ?? model.nextStoreDueDate(card);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: card.isStoreCredit
                      ? Icons.storefront_outlined
                      : Icons.credit_card_rounded,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.name, style: theme.textTheme.titleMedium),
                      Text(
                        card.isStoreCredit
                            ? (card.archived
                                  ? 'Crédito de almacén archivado'
                                  : 'Crédito de almacén · USD')
                            : card.archived
                            ? 'Archivada'
                            : 'Tarjeta de crédito · USD',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (model.canWrite && !card.archived)
                  PopupMenuButton<String>(
                    tooltip: 'Opciones de ${card.name}',
                    onSelected: (action) => action == 'edit'
                        ? _edit(context, card: card)
                        : _archive(context, card),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(
                          card.isStoreCredit
                              ? 'Editar crédito'
                              : 'Editar tarjeta',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        enabled: card.canArchive,
                        child: Text(
                          card.canArchive
                              ? (card.isStoreCredit
                                    ? 'Archivar crédito'
                                    : 'Archivar tarjeta')
                              : 'Tiene deuda o cuotas pendientes',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              Usd.format(card.debtCents),
              style: theme.textTheme.headlineSmall,
            ),
            Text(
              'Cuotas pendientes: ${card.pendingInstallments}',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                if (cycle != null)
                  _date(
                    context,
                    'Corte · día ${card.settings.closingDay}',
                    card.archived ? '—' : _dateLabel(cycle.closingDate),
                  ),
                _date(
                  context,
                  'Vence · día ${card.settings.dueDay}',
                  card.archived || due == null ? '—' : _dateLabel(due),
                ),
              ],
            ),
            if (!card.archived && !card.isStoreCredit) ...[
              const SizedBox(height: 12),
              Text(
                'Estas fechas indican el próximo corte. El pago requiere confirmación.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (!card.archived && model.canCreatePurchase)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: _cardActions(context, card),
              ),
            if (model.purchasesLoading)
              const LinearProgressIndicator()
            else if (model.purchasesError != null) ...[
              Text(
                model.purchasesError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              TextButton(
                onPressed: model.retryPurchases,
                child: const Text('Reintentar compras'),
              ),
            ],
            if (model.purchasesFromCache && !model.purchasesLoading)
              Text(
                'Compras pendientes de sincronización.',
                style: theme.textTheme.bodySmall,
              ),
            if (!model.purchasesLoading &&
                model.purchasesError == null &&
                model.purchasesFor(card.id).isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Sin compras registradas. Agrega una compra nueva o un plan que ya empezaste a pagar.',
                ),
              ),
            for (final purchase in model.purchasesFor(card.id))
              _purchaseTile(context, card, purchase),
            if (model.paymentsLoading) const LinearProgressIndicator(),
            if (model.paymentsError != null) ...[
              Text(
                model.paymentsError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              TextButton(
                onPressed: model.retryPayments,
                child: const Text('Reintentar pagos'),
              ),
            ],
            if (model.paymentsFromCache && !model.paymentsLoading)
              Text(
                'Pagos pendientes de sincronización.',
                style: theme.textTheme.bodySmall,
              ),
            for (final payment in model.paymentsFor(card.id))
              ExpansionTile(
                key: PageStorageKey('card-payment-${payment.id}'),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '${payment.cancelled ? 'Pago anulado' : 'Pago confirmado'} · ${Usd.format(payment.totalCents)}',
                ),
                subtitle: Text(
                  'Período ${payment.period} · ${_dateLabel(payment.date)}',
                ),
                children: [
                  Text(
                    'Cuenta: ${model.allPaymentAccounts.where((a) => a.id == payment.accountId).firstOrNull?.name ?? 'No disponible'}',
                  ),
                  for (final item in payment.items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.description),
                      subtitle: Text(
                        'Cuota ${item.number} · ${Usd.format(item.amountCents)} · ${(CatalogScope.maybeOf(context)?.category(item.category) ?? item.category).label}',
                      ),
                    ),
                  if (model.canCancelPayment(payment))
                    TextButton.icon(
                      onPressed: () => _cancelPayment(context, payment),
                      icon: const Icon(Icons.undo),
                      label: const Text('Anular pago'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _purchaseTile(
    BuildContext context,
    CreditCard card,
    CardPurchase purchase,
  ) {
    final category =
        CatalogScope.maybeOf(context)?.category(purchase.category) ??
        purchase.category;
    final next = purchase.nextPending;
    return ExpansionTile(
      key: PageStorageKey('card-purchase-${purchase.id}'),
      tilePadding: EdgeInsets.zero,
      title: Text('${category.emoji} ${purchase.description}'),
      subtitle: Text(
        '${Usd.format(purchase.remainingCents)} pendientes · ${purchase.paidCount}/${purchase.installments} pagadas',
      ),
      children: [
        if (model.canChangePurchase(purchase))
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => _purchase(context, card, purchase),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar compra'),
              ),
              TextButton.icon(
                onPressed: () => _deletePurchase(context, purchase),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Eliminar compra'),
              ),
            ],
          ),
        if (model.role == UserRole.admin &&
            purchase.paidInstallments.isNotEmpty)
          const Text(
            'Para editar o eliminar esta compra, anula primero sus pagos confirmados.',
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${category.label} · Total ${Usd.format(purchase.totalCents)}\nCompra: ${_dateLabel(purchase.date)}',
          ),
        ),
        if (next != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Próxima cuota: $next de ${purchase.installments} · ${Usd.format(purchase.amountFor(next))} · ${_monthLabel(purchase.monthFor(next))}',
            ),
          ),
        for (var number = 1; number <= purchase.installments; number++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Cuota $number de ${purchase.installments} · ${Usd.format(purchase.amountFor(number))}',
            ),
            subtitle: Text(
              '${_monthLabel(purchase.monthFor(number))} · ${number <= purchase.previouslyPaid
                  ? 'Pagada antes de Monedario'
                  : purchase.isPaid(number)
                  ? 'Pagada en Monedario'
                  : 'Pendiente'}',
            ),
          ),
      ],
    );
  }

  String _monthLabel(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  Widget _date(BuildContext context, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 4),
      Text(value, style: Theme.of(context).textTheme.titleMedium),
    ],
  );

  String _dateLabel(DateTime date) {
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
}
