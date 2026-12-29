import 'package:flutter/material.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/payment_due.dart';
import 'package:monedario/domain/models/recurring_expense.dart';
import 'package:monedario/ui/core/finance_widgets.dart';

import '../../accounts/view_models/accounts_view_model.dart';
import '../../credit_cards/view_models/credit_cards_view_model.dart';
import '../../credit_cards/views/credit_cards_screen.dart';
import '../../movements/views/movement_form.dart';
import '../../recurring/views/recurring_screen.dart';
import '../view_models/dues_view_model.dart';

class DuesScreen extends StatefulWidget {
  const DuesScreen({
    super.key,
    required this.vm,
    required this.accounts,
    required this.onBack,
  });
  final DuesViewModel vm;
  final AccountsViewModel accounts;
  final VoidCallback onBack;
  @override
  State<DuesScreen> createState() => _DuesScreenState();
}

class _DuesScreenState extends State<DuesScreen> {
  DateTime? _month;
  int? _day;
  DueType? _type;
  static const months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  void _selectMonth(DateTime? month) => setState(() {
    _month = month;
    _day = null;
  });

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Vencimientos'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: vm.error != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(vm.error!),
                      TextButton(
                        onPressed: vm.retry,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  )
                : vm.loading
                ? const CircularProgressIndicator()
                : _agenda(vm),
          ),
        ),
      ),
    );
  }

  Widget _agenda(DuesViewModel vm) {
    final current = DateTime(vm.today.year, vm.today.month);
    final month = _month ?? current;
    final monthly = vm.schedule(month: month, type: _type);
    final (:total, :variables) = vm.summarize(monthly);
    final rows = _month == null
        ? vm.schedule(type: _type)
        : monthly.where((d) => _day == null || d.date.day == _day).toList();
    final title = '${months[month.month - 1]} ${month.year}';
    String group(PaymentDue due) => due.date.isBefore(vm.today)
        ? 'Vencidos'
        : due.date == vm.today
        ? 'Hoy'
        : 'Próximos';
    final header = <Widget>[
      if (vm.cached)
        const SyncStatus(
          local: true,
          label: 'Datos del dispositivo. Sincronización pendiente.',
        ),
      Wrap(
        spacing: 8,
        children: [
          for (final type in <DueType?>[null, ...DueType.values])
            ChoiceChip(
              label: Text(type?.label ?? 'Todos'),
              selected: _type == type,
              onSelected: (_) => setState(() {
                _type = type;
                _day = null;
              }),
            ),
        ],
      ),
      const SizedBox(height: 12),
      BalanceCard(
        label: 'Pendiente · $title',
        value: variables > 0 && variables == monthly.length
            ? 'Por definir'
            : Usd.format(total),
        caption: variables == 0
            ? 'Pagos pendientes del mes: ${monthly.length}'
            : 'Importes variables sin sumar: $variables',
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        children: [
          ChoiceChip(
            label: const Text('Agenda'),
            selected: _month == null,
            onSelected: (_) => _selectMonth(null),
          ),
          ChoiceChip(
            label: const Text('Calendario'),
            selected: _month != null,
            onSelected: (_) => _selectMonth(current),
          ),
        ],
      ),
      if (_month == null)
        const Text('Vencidos, hoy y próximos 30 días')
      else ...[
        Row(
          children: [
            IconButton(
              tooltip: 'Mes anterior',
              onPressed: month == DateTime(1900)
                  ? null
                  : () => _selectMonth(DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Mes siguiente',
              onPressed: month == DateTime(2100, 12)
                  ? null
                  : () => _selectMonth(DateTime(month.year, month.month + 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        _calendar(month, monthly.map((d) => d.date.day).toSet()),
        if (_day != null)
          TextButton(
            onPressed: () => setState(() => _day = null),
            child: const Text('Ver todo el mes'),
          ),
      ],
      if (rows.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text(
            'Sin pagos pendientes para esta selección.',
            textAlign: TextAlign.center,
          ),
        ),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: header.length + rows.length,
      itemBuilder: (context, index) {
        if (index < header.length) return header[index];
        final i = index - header.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 0 || group(rows[i]) != group(rows[i - 1]))
              Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 8),
                child: Text(
                  group(rows[i]),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            _bill(vm, rows[i]),
          ],
        );
      },
    );
  }

  Widget _calendar(DateTime month, Set<int> days) {
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = month.weekday - 1;
    final colors = Theme.of(context).colorScheme;
    Widget cell(int day) {
      if (day < 1 || day > count) return const SizedBox.shrink();
      final marked = days.contains(day);
      final selected = _day == day;
      return Semantics(
        selected: selected,
        label: marked ? 'Con vencimientos' : null,
        child: InkWell(
          onTap: () => setState(() => _day = selected ? null : day),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 48),
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: selected
                  ? colors.primary
                  : marked
                  ? colors.primaryContainer
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  child: Text(
                    '$day',
                    style: TextStyle(
                      color: selected
                          ? colors.onPrimary
                          : marked
                          ? colors.onPrimaryContainer
                          : null,
                    ),
                  ),
                ),
                if (marked)
                  Icon(
                    Icons.circle,
                    size: 6,
                    color: selected
                        ? colors.onPrimary
                        : colors.onPrimaryContainer,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Table(
      children: [
        TableRow(
          children: [
            for (final label in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
              Center(child: Text(label)),
          ],
        ),
        for (var start = 1 - offset; start <= count; start += 7)
          TableRow(children: [for (var i = 0; i < 7; i++) cell(start + i)]),
      ],
    );
  }

  Widget _bill(DuesViewModel vm, PaymentDue due) {
    final amount = vm.amount(due);
    final overdue = due.date.isBefore(vm.today);
    VoidCallback? pay;
    if (!vm.cached) {
      if (due is CardDue && vm.cards.canPay) {
        pay = () =>
            showCardPayment(context, vm.cards, due.card, period: due.period);
      } else if (due is ExpenseDue && vm.model.canWrite) {
        pay = () => showRecurringForm(context, vm.model, widget.accounts, due);
      }
    }
    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              due is ExpenseDue ? 'Recurrente · ${due.title}' : due.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              movementDateLabel(due.date),
              style: TextStyle(
                color: overdue ? Theme.of(context).colorScheme.error : null,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    amount == null ? 'Importe variable' : Usd.format(amount),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (pay != null)
                    FilledButton.tonal(
                      onPressed: pay,
                      child: const Text('Pagar'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
