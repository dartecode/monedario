import 'package:flutter/material.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/card_purchase.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/safe_sheet.dart';

import '../view_models/credit_cards_view_model.dart';

class CardPurchaseForm extends StatefulWidget {
  const CardPurchaseForm({
    super.key,
    required this.model,
    required this.card,
    this.purchase,
  });
  final CreditCardsViewModel model;
  final CreditCard card;
  final CardPurchase? purchase;

  @override
  State<CardPurchaseForm> createState() => _CardPurchaseFormState();
}

class _CardPurchaseFormState extends State<CardPurchaseForm> {
  final _form = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.purchase?.description,
  );
  late final _amount = TextEditingController(
    text: widget.purchase == null
        ? ''
        : Usd.format(widget.purchase!.totalCents).replaceFirst(r'$', ''),
  );
  late final _installments = TextEditingController(
    text: '${widget.purchase?.installments ?? 1}',
  );
  late final _paid = TextEditingController(
    text: '${widget.purchase?.previouslyPaid ?? 0}',
  );
  late final _id = widget.purchase?.id ?? widget.model.newPurchaseId();
  late DateTime _date =
      widget.purchase?.date ?? DateUtils.dateOnly(DateTime.now());
  late DateTime _firstMonth =
      widget.purchase?.firstMonth ??
      widget.model.suggestedFirstMonth(widget.card, _date);
  late String? _categoryId = widget.purchase?.category.name;
  late bool _historical = (widget.purchase?.previouslyPaid ?? 0) > 0;
  late bool _monthOverridden = widget.purchase != null;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_description, _amount, _installments, _paid]) {
      controller.dispose();
    }
    super.dispose();
  }

  CardPurchase _purchase(MovementCategory category) => CardPurchase(
    id: _id,
    cardId: widget.card.id,
    description: _description.text,
    category: category,
    date: _date,
    totalCents: Usd.parse(_amount.text) ?? 0,
    installments: int.tryParse(_installments.text) ?? 0,
    firstMonth: _firstMonth,
    previouslyPaid: _historical ? int.tryParse(_paid.text) ?? -1 : 0,
  );

  Future<void> _pickDate({required bool firstMonth}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: firstMonth ? _firstMonth : _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDatePickerMode: firstMonth
          ? DatePickerMode.year
          : DatePickerMode.day,
      helpText: firstMonth
          ? 'Elige una fecha del mes de la primera cuota'
          : 'Fecha de compra',
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (firstMonth) {
        _firstMonth = DateTime(selected.year, selected.month);
        _monthOverridden = true;
      } else {
        _date = selected;
        if (!_monthOverridden) {
          _firstMonth = widget.model.suggestedFirstMonth(widget.card, selected);
        }
      }
    });
  }

  Future<void> _save(List<MovementCategory> categories) async {
    if (_saving || !_form.currentState!.validate()) return;
    final category = categories.where((c) => c.name == _categoryId).firstOrNull;
    if (category == null) return;
    final purchase = _purchase(category);
    final validation = purchase.validate(
      requireActiveCategory:
          widget.purchase?.category.name != purchase.category.name,
    );
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = widget.purchase == null
        ? await widget.model.createPurchase(purchase)
        : await widget.model.updatePurchase(purchase);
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
    final categories = (catalogs?.categories ?? MovementCategory.values)
        .where(
          (c) =>
              c.type == MovementType.expense &&
              (c.active || c.name == widget.purchase?.category.name),
        )
        .toList();
    final original = widget.purchase?.category;
    if (original != null && !categories.any((c) => c.name == original.name)) {
      categories.add(original);
    }
    final selectedCategory = categories
        .where((c) => c.name == _categoryId)
        .firstOrNull;
    final preview = _purchase(
      selectedCategory ?? MovementCategory.otherExpense,
    );
    final validPlan =
        preview.installments >= 1 &&
        preview.installments <= 120 &&
        preview.totalCents >= preview.installments &&
        preview.previouslyPaid >= 0 &&
        preview.previouslyPaid <= preview.installments;
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) => PopScope(
        canPop: !_saving,
        child: SafeSheetBody(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.card.isStoreCredit
                      ? (widget.purchase == null
                            ? 'Compra a crédito en almacén'
                            : 'Editar compra en almacén')
                      : widget.purchase == null
                      ? 'Nueva compra con tarjeta'
                      : 'Editar compra con tarjeta',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(widget.card.name),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _description,
                  enabled: !_saving,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Descripción de la compra',
                    hintText: 'Ej. Refrigeradora',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Describe la compra.'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _amount,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    helperText: widget.card.isStoreCredit
                        ? 'Suma de todas las cuotas, incluidos los intereses.'
                        : null,
                    helperMaxLines: 2,
                    labelText: 'Importe total · USD',
                    hintText: '600.00',
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (value) => (Usd.parse(value ?? '') ?? 0) <= 0
                      ? 'Escribe un importe válido con hasta dos decimales.'
                      : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('purchase-category-${selectedCategory?.name}'),
                  initialValue: selectedCategory?.name,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c.name,
                        child: Text(
                          '${c.emoji} ${c.label}${c.active ? '' : ' (inactiva)'}',
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _categoryId = value),
                  validator: (value) => value == null
                      ? 'Selecciona una categoría de gasto.'
                      : null,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _pickDate(firstMonth: false),
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    'Compra: ${_date.day}/${_date.month}/${_date.year}',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _installments,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Número de cuotas',
                    helperText: widget.card.isStoreCredit
                        ? 'De 1 a 120 cuotas mensuales'
                        : 'Sin intereses · de 1 a 120 cuotas',
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (value) {
                    final number = int.tryParse(value ?? '') ?? 0;
                    return number < 1 || number > 120
                        ? 'Elige entre 1 y 120 cuotas.'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickDate(firstMonth: true),
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(
                    'Primera cuota: ${_firstMonth.month}/${_firstMonth.year}',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.card.isStoreCredit
                      ? 'Elige el mes de la primera cuota del plan original.'
                      : 'Verifica el mes de la primera cuota del plan original. Puedes cambiarlo si el corte de tu tarjeta indica otro mes.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Compra con cuotas ya pagadas'),
                  value: _historical,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _historical = value),
                ),
                if (_historical) ...[
                  TextFormField(
                    controller: _paid,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cuotas ya pagadas',
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      final number = int.tryParse(value ?? '') ?? -1;
                      return number < 0 || number > preview.installments
                          ? 'Revisa las cuotas pagadas.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Las cuotas ya pagadas no reducen el saldo inicial ni cuentan como gastos nuevos.',
                  ),
                ],
                if (validPlan) ...[
                  const SizedBox(height: 24),
                  Card.filled(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pendiente: ${Usd.format(preview.remainingCents)}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            'Cuotas pendientes: ${preview.pendingInstallments}',
                          ),
                          if (preview.pendingInstallments > 0)
                            Text(
                              'Próxima: ${preview.previouslyPaid + 1} de ${preview.installments} · ${Usd.format(preview.amountFor(preview.previouslyPaid + 1))}',
                            ),
                          if (preview.totalCents % preview.installments != 0)
                            const Text(
                              'Los centavos adicionales se reparten en las primeras cuotas.',
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  widget.purchase == null
                      ? 'Registrar esta compra no cambia tus saldos bancarios ni los gastos pagados del resumen.'
                      : 'Al guardar se recalculan la deuda y las cuotas pendientes. Tus saldos bancarios no cambian.',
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
                          !(widget.purchase == null
                              ? widget.model.canCreatePurchase
                              : widget.model.canChangePurchase(
                                  widget.purchase!,
                                )) ||
                          (catalogs != null &&
                              (catalogs.fromCache || catalogs.error != null))
                      ? null
                      : () => _save(categories),
                  child: Text(_saving ? 'Guardando…' : 'Guardar compra'),
                ),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
