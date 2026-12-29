import 'package:flutter/material.dart';
import 'package:monedario/domain/models/credit_card.dart';
import 'package:monedario/ui/core/safe_sheet.dart';

import '../view_models/credit_cards_view_model.dart';

class CreditCardForm extends StatefulWidget {
  const CreditCardForm({
    super.key,
    required this.model,
    this.card,
    this.storeCredit = false,
  });
  final bool storeCredit;
  final CreditCardsViewModel model;
  final CreditCard? card;

  @override
  State<CreditCardForm> createState() => _CreditCardFormState();
}

class _CreditCardFormState extends State<CreditCardForm> {
  bool get _store => widget.card?.isStoreCredit ?? widget.storeCredit;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.card?.name);
  late final _id = widget.card?.id ?? widget.model.newId();
  late int? _closingDay = widget.card?.settings.closingDay;
  late int? _dueDay = widget.card?.settings.dueDay;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final settings = CreditCardSettings(
      name: _name.text.trim(),
      closingDay: _store ? null : _closingDay!,
      dueDay: _dueDay!,
    );
    final error = await widget.model.save(
      _id,
      settings,
      creating: widget.card == null,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, CreditCard(id: _id, settings: settings));
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  Widget _dayField({required bool closing}) => DropdownButtonFormField<int>(
    key: ValueKey(closing ? 'card-closing-day' : 'card-due-day'),
    initialValue: closing ? _closingDay : _dueDay,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: closing ? 'Día de corte' : 'Día de vencimiento',
    ),
    hint: const Text('Elegir día'),
    items: [
      for (var day = 1; day <= 31; day++)
        DropdownMenuItem(value: day, child: Text('Día $day')),
    ],
    onChanged: _saving
        ? null
        : (day) => setState(() {
            if (closing) {
              _closingDay = day;
            } else {
              _dueDay = day;
            }
          }),
    validator: (day) => day == null ? 'Selecciona un día.' : null,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: SafeSheetBody(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _store
                  ? (widget.card == null
                        ? 'Nuevo crédito de almacén'
                        : 'Editar crédito de almacén')
                  : widget.card == null
                  ? 'Nueva tarjeta de crédito'
                  : 'Editar tarjeta',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              _store
                  ? 'Indica el día de pago mensual. Después podrás registrar tus compras en cuotas.'
                  : 'Configura las fechas de tu estado de cuenta.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              enabled: !_saving,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: _store
                    ? 'Nombre del almacén'
                    : 'Nombre de la tarjeta',
                hintText: _store
                    ? 'Ej. Almacenes del Hogar'
                    : 'Ej. Visa del hogar',
              ),
              validator: (name) => name == null || name.trim().isEmpty
                  ? _store
                        ? 'Escribe el nombre del almacén.'
                        : 'Escribe el nombre de la tarjeta.'
                  : null,
            ),
            const SizedBox(height: 16),
            if (_store)
              _dayField(closing: false)
            else
              LayoutBuilder(
                builder: (context, constraints) =>
                    constraints.maxWidth < 320 ||
                        MediaQuery.textScalerOf(context).scale(1) > 1.3
                    ? Column(
                        children: [
                          _dayField(closing: true),
                          const SizedBox(height: 16),
                          _dayField(closing: false),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _dayField(closing: true)),
                          const SizedBox(width: 16),
                          Expanded(child: _dayField(closing: false)),
                        ],
                      ),
              ),
            const SizedBox(height: 16),
            Text(
              _store ? 'Si el día no existe en un mes, se usa el último día.' : 'Si el día no existe en un mes, se usa el último día. El vencimiento se calcula después del corte.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              _store ? 'El saldo bancario cambia al confirmar un pago.' : 'Crear una tarjeta no cambia el saldo de tus cuentas bancarias.',
              style: Theme.of(context).textTheme.bodySmall,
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
                    : _store
                    ? (widget.card == null
                          ? 'Guardar y agregar cuotas'
                          : 'Guardar crédito')
                    : 'Guardar tarjeta',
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
