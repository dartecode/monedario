import 'package:flutter/material.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/card_payment.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/safe_sheet.dart';

import '../view_models/credit_cards_view_model.dart';

class CardPaymentForm extends StatefulWidget {
  const CardPaymentForm({
    super.key,
    required this.model,
    required this.card,
    this.initialPeriod,
  });
  final DateTime? initialPeriod;
  final CreditCardsViewModel model;
  final CreditCard card;
  @override
  State<CardPaymentForm> createState() => _CardPaymentFormState();
}

class _CardPaymentFormState extends State<CardPaymentForm> {
  late final _id = widget.model.newPaymentId();
  late DateTime? _period =
      widget.initialPeriod ??
      widget.model.periodsFor(widget.card.id).firstOrNull;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String? _accountId;
  CardPayment? _submitted;
  bool _saving = false;
  String? _error;

  Future<void> _save(List<CardPaymentItem> items) async {
    if (_saving || _period == null || _accountId == null || items.isEmpty) {
      return;
    }
    final payment =
        _submitted ??
        CardPayment(
          id: _id,
          cardId: widget.card.id,
          accountId: _accountId!,
          date: _date,
          period: paymentMonthKey(_period!),
          totalCents: items.fold<int>(0, (sum, item) => sum + item.amountCents),
          items: items,
        );
    setState(() {
      _saving = true;
      _error = null;
      _submitted = payment;
    });
    final error = await widget.model.confirmPayment(payment);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = CatalogScope.maybeOf(context);
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final periods = {
          ...widget.model.periodsFor(widget.card.id),
          ?_period,
        }.toList()..sort();
        final items =
            _submitted?.items ??
            (_period == null
                ? <CardPaymentItem>[]
                : widget.model.itemsFor(widget.card.id, _period!));
        final total = items.fold<int>(0, (sum, item) => sum + item.amountCents);
        final selectedAccount = widget.model.paymentAccounts
            .where((a) => a.id == _accountId)
            .firstOrNull;
        final groups = <String, int>{};
        for (final item in items) {
          groups.update(
            item.category.name,
            (value) => value + item.amountCents,
            ifAbsent: () => item.amountCents,
          );
        }
        return PopScope(
          canPop: !_saving,
          child: SafeSheetBody(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.card.isStoreCredit
                      ? 'Pagar cuotas del almacén'
                      : 'Pagar período de tarjeta',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(widget.card.name),
                const SizedBox(height: 24),
                DropdownButtonFormField<DateTime>(
                  initialValue: _period,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Período de vencimiento',
                  ),
                  items: [
                    for (final period in periods)
                      DropdownMenuItem(
                        value: period,
                        child: Text(paymentMonthKey(period)),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _period = value;
                          _submitted = null;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('payment-account-${selectedAccount?.id}'),
                  initialValue: selectedAccount?.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cuenta bancaria de origen',
                  ),
                  items: [
                    for (final account in widget.model.paymentAccounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          '${account.name} · ${Usd.format(account.balanceCents)}',
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _accountId = value;
                          _submitted = null;
                        }),
                ),
                if (widget.model.paymentAccounts.isEmpty)
                  const Text('Agrega una cuenta bancaria activa para pagar.'),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    'Fecha de pago: ${_date.day}/${_date.month}/${_date.year}',
                  ),
                  onPressed: _saving
                      ? null
                      : () async {
                          final selected = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2100, 12, 31),
                          );
                          if (selected != null && mounted) {
                            setState(() {
                              _date = selected;
                              _submitted = null;
                            });
                          }
                        },
                ),
                const SizedBox(height: 24),
                Text(
                  'Cuotas incluidas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (items.isEmpty)
                  const Text('Este período no tiene cuotas pendientes.'),
                for (final item in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.description),
                    subtitle: Text(
                      'Cuota ${item.number} de ${widget.model.purchasesFor(widget.card.id).where((p) => p.id == item.purchaseId).firstOrNull?.installments ?? '—'} · ${(catalogs?.category(item.category) ?? item.category).label}\n${Usd.format(item.amountCents)}',
                    ),
                  ),
                const Divider(),
                for (final entry in groups.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${(catalogs?.category(items.firstWhere((i) => i.category.name == entry.key).category) ?? items.firstWhere((i) => i.category.name == entry.key).category).label}: ${Usd.format(entry.value)}',
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Pago completo: ${Usd.format(total)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'La cuenta elegida cubrirá el total. No puedes pagar una parte. El gasto contará en la fecha de pago y conservará las categorías de las compras.',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed:
                      _saving ||
                          !widget.model.canPay ||
                          selectedAccount == null ||
                          items.isEmpty
                      ? null
                      : () => _save(items),
                  child: Text(
                    _saving ? 'Confirmando…' : 'Confirmar pago completo',
                  ),
                ),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
