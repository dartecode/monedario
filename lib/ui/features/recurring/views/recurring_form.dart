import 'package:flutter/material.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/recurring_expense.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/safe_sheet.dart';

import '../../movements/views/movement_form.dart';
import '../view_models/recurring_view_model.dart';

class RecurringForm extends StatefulWidget {
  const RecurringForm({super.key, required this.model});
  final RecurringViewModel model;
  @override
  State<RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<RecurringForm> {
  final _key = GlobalKey<FormState>();
  late final _id = widget.model.repository.newId();
  String _name = '';
  MovementCategory? _category;
  Frequency _frequency = Frequency.monthly;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _variable = false;
  int? _amount;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    _key.currentState!.save();
    setState(() => _saving = true);
    final error = await widget.model.create(
      RecurringExpense(
        id: _id,
        name: _name,
        category: _category!,
        amountCents: _variable ? null : _amount,
        firstDue: _date,
        frequency: _frequency,
      ),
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
    final categories =
        (CatalogScope.maybeOf(context)?.categories ?? MovementCategory.values)
            .where((c) => c.type == MovementType.expense && c.active);
    const gap = SizedBox(height: 16);
    return PopScope(
      canPop: !_saving,
      child: SafeSheetBody(
        child: AbsorbPointer(
          absorbing: _saving,
          child: Form(
            key: _key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Nuevo gasto recurrente',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                gap,
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    hintText: 'Internet, luz, agua…',
                  ),
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Escribe un nombre.'
                      : null,
                  onSaved: (v) => _name = v!.trim(),
                ),
                gap,
                DropdownButtonFormField<MovementCategory>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c,
                        child: Text('${c.emoji}  ${c.label}'),
                      ),
                  ],
                  onChanged: (c) => _category = c,
                  validator: (c) => c == null || !categories.contains(c)
                      ? 'Elige una categoría activa.'
                      : null,
                ),
                gap,
                DropdownButtonFormField<Frequency>(
                  initialValue: _frequency,
                  decoration: const InputDecoration(labelText: 'Frecuencia'),
                  items: [
                    for (final f in Frequency.values)
                      DropdownMenuItem(value: f, child: Text(f.label)),
                  ],
                  onChanged: (f) => _frequency = f!,
                ),
                gap,
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    'Primer vencimiento · ${movementDateLabel(_date)}',
                  ),
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100, 12, 31),
                    );
                    if (date != null && mounted) setState(() => _date = date);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Importe variable'),
                  subtitle: Text(
                    _variable
                        ? 'Ingresa el importe al pagar.'
                        : 'Puedes ajustar el importe en cada pago.',
                  ),
                  value: _variable,
                  onChanged: (v) => setState(() => _variable = v),
                ),
                if (!_variable)
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Importe en USD',
                      hintText: '0.00',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) => (Usd.parse(v ?? '') ?? 0) > 0 ? null : 'Ingresa un importe positivo con hasta dos decimales.',
                    onSaved: (v) => _amount = Usd.parse(v!),
                  ),
                gap,
                const Text('El saldo solo cambia cuando confirmas el pago.'),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                gap,
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Guardando…' : 'Guardar recurrencia'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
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
