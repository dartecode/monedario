import 'package:flutter/material.dart';

import 'package:monedario/ui/core/safe_sheet.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/views/account_identity.dart';
import 'package:monedario/ui/features/movements/views/movement_form.dart';
import 'package:monedario/domain/models/transfer.dart';

import '../view_models/transfers_view_model.dart';

class TransferForm extends StatefulWidget {
  const TransferForm({
    super.key,
    required this.model,
    required this.accounts,
    required this.canWrite,
    this.transfer,
    this.initialSourceId,
  });
  final TransfersViewModel model;
  final List<BankAccount> accounts;
  final bool Function() canWrite;
  final BankTransfer? transfer;
  final String? initialSourceId;
  @override
  State<TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<TransferForm> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.transfer?.id ?? widget.model.newId();
  late final _amount = TextEditingController(
    text: widget.transfer == null
        ? ''
        : Usd.format(widget.transfer!.amountCents).substring(1),
  );
  late final _description = TextEditingController(
    text: widget.transfer?.description,
  );
  late String? _sourceId = widget.transfer?.sourceId ?? widget.initialSourceId;
  late String? _destinationId = widget.transfer?.destinationId;
  late DateTime _date =
      widget.transfer?.date ?? DateUtils.dateOnly(DateTime.now());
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
      BankTransfer(
        id: _id,
        sourceId: _sourceId!,
        destinationId: _destinationId!,
        amountCents: Usd.parse(_amount.text)!,
        date: _date,
        description: _description.text.trim(),
      ),
      creating: widget.transfer == null,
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

  Widget _accountField({required bool source}) =>
      DropdownButtonFormField<String>(
        initialValue: source ? _sourceId : _destinationId,
        isExpanded: true,
        itemHeight: 56,
        decoration: InputDecoration(
          labelText: source ? 'Cuenta de origen' : 'Cuenta de destino',
        ),
        items: [
          for (final account in widget.accounts.where(
            (account) => !account.archived,
          ))
            DropdownMenuItem(
              value: account.id,
              child: AccountIdentity(account: account),
            ),
        ],
        onChanged: _saving
            ? null
            : (id) => setState(() {
                if (source) {
                  _sourceId = id;
                } else {
                  _destinationId = id;
                }
              }),
        validator: (id) {
          if (id == null) {
            return source
                ? 'Selecciona la cuenta de origen.'
                : 'Selecciona la cuenta de destino.';
          }
          if (!source && id == _sourceId) {
            return 'El destino debe ser diferente del origen.';
          }
          return null;
        },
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
              widget.transfer == null
                  ? 'Nueva transferencia'
                  : 'Editar transferencia',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 24),
            _accountField(source: true),
            const SizedBox(height: 16),
            _accountField(source: false),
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
              ),
              validator: (text) {
                final cents = Usd.parse(text ?? '');
                return cents == null || cents <= 0
                    ? 'Ingresa un importe mayor que cero, con punto y hasta 2 decimales.'
                    : null;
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
                      if (date != null && mounted) setState(() => _date = date);
                    },
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Fecha: ${movementDateLabel(_date)}'),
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
            const Text(
              'El importe sale de la cuenta de origen y entra en la de destino. La transferencia no cuenta como ingreso ni como gasto.',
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
              child: Text(_saving ? 'Guardando…' : 'Guardar transferencia'),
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
