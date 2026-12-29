import 'package:flutter/material.dart';

import 'package:monedario/domain/models/recurring_expense.dart';

import 'package:monedario/ui/core/safe_sheet.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/views/account_identity.dart';
import 'package:monedario/domain/models/movement.dart';

import '../view_models/movements_view_model.dart';

String movementDateLabel(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class MovementForm extends StatefulWidget {
  const MovementForm({
    super.key,
    required this.model,
    required this.accounts,
    required this.canWrite,
    this.movement,
    this.due,
    this.initialAccountId,
  });

  final MovementsViewModel model;
  final List<BankAccount> accounts;
  final bool Function() canWrite;
  final ExpenseDue? due;
  final Movement? movement;
  final String? initialAccountId;

  @override
  State<MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends State<MovementForm> {
  final _form = GlobalKey<FormState>();
  late final _id =
      widget.due?.id ?? widget.movement?.id ?? widget.model.newId();
  late final _amount = TextEditingController(
    text: widget.due?.series.amountCents != null
        ? Usd.format(widget.due!.series.amountCents!).substring(1)
        : widget.movement == null
        ? ''
        : Usd.format(widget.movement!.amountCents).substring(1),
  );
  late final _description = TextEditingController(
    text: widget.due?.series.name ?? widget.movement?.description,
  );
  late MovementType _type = widget.movement?.type ?? MovementType.expense;
  late String? _accountId =
      widget.movement?.accountId ?? widget.initialAccountId;
  late MovementCategory? _category =
      widget.due?.series.category ?? widget.movement?.category;
  late DateTime _date =
      widget.movement?.date ?? DateUtils.dateOnly(DateTime.now());
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!widget.canWrite()) {
      setState(
        () => _error =
            'Necesitas conexión y permisos de administrador para guardar.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.model.save(
      Movement(
        id: _id,
        accountId: _accountId!,
        type: _type,
        amountCents: Usd.parse(_amount.text)!,
        date: _date,
        category: _category!,
        description: _description.text.trim(),
      ),
      creating: widget.movement == null,
    );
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
    final categories = [...(catalogs?.categories ?? MovementCategory.values)];
    if (_category != null && !categories.contains(_category)) {
      categories.add(_category!);
    }
    return PopScope(
      canPop: !_saving,
      child: SafeSheetBody(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.due != null
                    ? 'Pagar ${widget.due!.series.name}'
                    : widget.movement == null
                    ? 'Nuevo movimiento'
                    : 'Editar movimiento',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              if (widget.due != null)
                Text('Vencimiento · ${movementDateLabel(widget.due!.date)}'),
              if (!_id.startsWith('rec_'))
                SegmentedButton<MovementType>(
                  segments: const [
                    ButtonSegment(
                      value: MovementType.expense,
                      label: Text('Gasto'),
                      icon: Icon(Icons.arrow_upward),
                    ),
                    ButtonSegment(
                      value: MovementType.income,
                      label: Text('Ingreso'),
                      icon: Icon(Icons.arrow_downward),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: _saving
                      ? null
                      : (types) => setState(() {
                          _type = types.single;
                          _category = null;
                        }),
                ),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: _accountId,
                isExpanded: true,
                itemHeight: 56,
                decoration: const InputDecoration(labelText: 'Cuenta bancaria'),
                items: [
                  for (final account in widget.accounts.where(
                    (a) => !a.archived,
                  ))
                    DropdownMenuItem(
                      value: account.id,
                      child: AccountIdentity(account: account),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (id) => setState(() => _accountId = id),
                validator: (id) =>
                    id == null ? 'Selecciona la cuenta bancaria.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                style: Theme.of(context).textTheme.titleLarge,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Importe en USD',
                  hintText: '0.00',
                  prefixText: '\$ ',
                ),
                validator: (text) {
                  final cents = Usd.parse(text ?? '');
                  return cents == null || cents <= 0
                      ? 'Ingresa un importe mayor que cero, con punto y hasta 2 decimales.'
                      : null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<MovementCategory>(
                key: ValueKey(_type),
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final category in categories.where(
                    (c) => c.type == _type && (c.active || c == _category),
                  ))
                    DropdownMenuItem(
                      value: category,
                      child: Row(
                        children: [
                          Text(category.emoji),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${category.label}${category.active ? '' : ' · Desactivada'}',
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (category) => setState(() => _category = category),
                validator: (category) {
                  if (category == null) return 'Selecciona una categoría.';
                  final current = catalogs?.category(category) ?? category;
                  if (!current.active &&
                      category != widget.movement?.category) {
                    return 'Selecciona una categoría activa.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2100, 12, 31),
                        );
                        if (date != null && mounted) {
                          setState(() => _date = date);
                        }
                      },
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  widget.due == null
                      ? 'Fecha: ${movementDateLabel(_date)}'
                      : 'Fecha de pago · ${movementDateLabel(_date)}',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                enabled: !_saving,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _type == MovementType.expense
                    ? 'Se registrará como gasto pagado y se descontará del saldo.'
                    : 'El importe se sumará al saldo de la cuenta.',
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving
                      ? 'Guardando…'
                      : widget.due == null
                      ? 'Guardar movimiento'
                      : 'Confirmar pago',
                ),
              ),
              TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
