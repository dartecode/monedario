import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:monedario/ui/features/accounts/views/account_identity.dart';

import '../view_models/dashboard_view_model.dart';

class DashboardFilters extends StatelessWidget {
  const DashboardFilters({
    super.key,
    required this.model,
    required this.periodLabel,
    required this.onChooseDates,
  });
  final DashboardViewModel model;
  final String periodLabel;
  final Future<void> Function() onChooseDates;

  @override
  Widget build(BuildContext context) => Card.filled(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              // Preserve readable, side-by-side controls with enlarged system text.
              final width = scale > 1.3
                  ? math.max(constraints.maxWidth, 288 * scale)
                  : constraints.maxWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _periodFilter()),
                      const SizedBox(width: 12),
                      Expanded(flex: 3, child: _accountFilter()),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              IconButton(
                tooltip: 'Período anterior',
                onPressed: model.canShift(-1) ? () => model.shift(-1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Tooltip(
                  message: periodLabel,
                  child: TextButton(
                    onPressed: onChooseDates,
                    child: Text(
                      periodLabel,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Período siguiente',
                onPressed: model.canShift(1) ? () => model.shift(1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _periodFilter() => DropdownButtonFormField<DashboardPeriod>(
    key: ValueKey(model.period),
    initialValue: model.period,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Período',
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    selectedItemBuilder: (context) => [
      for (final period in DashboardPeriod.values) _selectedLabel(period.label),
    ],
    items: [
      for (final period in DashboardPeriod.values)
        DropdownMenuItem(
          value: period,
          child: Text(
            period.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (period) async {
      if (period == null) return;
      model.selectPeriod(period);
      if (period == DashboardPeriod.custom) await onChooseDates();
    },
  );

  Widget _accountFilter() => DropdownButtonFormField<String>(
    key: ValueKey(model.accountId ?? 'dashboard-all'),
    initialValue: model.accountId ?? '',
    isExpanded: true,
    itemHeight: 56,
    decoration: const InputDecoration(
      labelText: 'Cuenta',
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    selectedItemBuilder: (context) => [
      _selectedLabel('Todas las cuentas'),
      for (final account in model.accounts)
        _selectedLabel(
          '${account.archived ? 'Archivada · ' : ''}${account.name}',
        ),
      if (model.accountId != null && model.selectedAccount == null)
        _selectedLabel('Cuenta no disponible'),
    ],
    items: [
      const DropdownMenuItem(
        value: '',
        child: Text(
          'Todas las cuentas',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      for (final account in model.accounts)
        DropdownMenuItem(
          value: account.id,
          child: AccountIdentity(
            account: account,
            size: 24,
            prefix: account.archived ? 'Archivada · ' : '',
          ),
        ),
      if (model.accountId != null && model.selectedAccount == null)
        DropdownMenuItem(
          value: model.accountId,
          child: const Text(
            'Cuenta no disponible',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (id) => model.selectAccount(id == '' ? null : id),
  );

  Widget _selectedLabel(String label) => Tooltip(
    message: label,
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}
