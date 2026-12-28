import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/ui/core/theme.dart';
import 'package:monedario/ui/features/catalogs/view_models/catalogs_view_model.dart';
import 'package:monedario/domain/models/movement.dart';
import 'package:monedario/domain/models/dashboard_report.dart';

import '../view_models/dashboard_view_model.dart';
import 'dashboard_charts.dart';
import 'dashboard_filters.dart';

const _incomeColor = AppColors.income;
const _expenseColor = AppColors.expense;
const _months = [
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
const _fullMonths = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
String _dateLabel(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.model,
    required this.role,
    required this.profileFromCache,
    this.sessionError,
    this.transferError,
    this.onRetryTransfers,
  });
  final DashboardViewModel model;
  final UserRole role;
  final bool profileFromCache;
  final String? sessionError;
  final String? transferError;
  final VoidCallback? onRetryTransfers;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardViewModel get _model => widget.model;

  Future<void> _chooseDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: DateTimeRange(
        start: _model.range.start,
        end: _model.range.endInclusive,
      ),
      helpText: 'Seleccionar período',
      saveText: 'Aplicar',
    );
    if (range != null && mounted) {
      _model.selectCustomRange(range.start, range.end);
    }
  }

  String get _periodLabel => switch (_model.period) {
    DashboardPeriod.month =>
      '${_fullMonths[_model.range.start.month - 1]} ${_model.range.start.year}',
    DashboardPeriod.year => '${_model.range.start.year}',
    _ =>
      '${_dateLabel(_model.range.start)} – ${_dateLabel(_model.range.endInclusive)}',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final theme = Theme.of(context);
      final catalog = CatalogScope.maybeOf(context);
      final report = _model.report;
      final showReport = _model.canShowReport;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            key: const PageStorageKey('dashboard'),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 104),
            children: [
              const PageHeading(
                title: 'Tu resumen',
                subtitle: 'Ingresos y gastos por período y cuenta',
              ),
              const SizedBox(height: 24),
              DashboardFilters(
                model: _model,
                periodLabel: _periodLabel,
                onChooseDates: _chooseDates,
              ),
              if (_model.loading) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              if (_model.accountsModel.error != null)
                _error(_model.accountsModel.error!, _model.accountsModel.retry),
              if (_model.movementsModel.error != null)
                _error(
                  _model.movementsModel.error!,
                  _model.movementsModel.retry,
                ),
              if (catalog?.error != null)
                _error(catalog!.error!, catalog.retry),
              if (widget.transferError != null)
                _error(widget.transferError!, widget.onRetryTransfers),
              if (widget.sessionError != null)
                _error(widget.sessionError!, null),
              const SizedBox(height: 8),
              Text(
                showReport
                    ? '${report.movementCount} ${report.movementCount == 1 ? 'movimiento' : 'movimientos'} en el período. El resumen excluye saldos iniciales y transferencias.'
                    : 'Esperando los movimientos para calcular el resumen.',
                style: theme.textTheme.bodySmall,
              ),
              if (showReport) ...[
                const SizedBox(height: 24),
                for (final type in [
                  MovementType.expense,
                  MovementType.income,
                ]) ...[
                  Card.filled(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconBadge(
                                icon: type == MovementType.expense
                                    ? Icons.donut_large_rounded
                                    : Icons.savings_outlined,
                                color: type == MovementType.expense
                                    ? AppColors.primary
                                    : _incomeColor,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  type == MovementType.expense
                                      ? 'Por categoría'
                                      : 'Ingresos por categoría',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            Usd.format(
                              type == MovementType.expense
                                  ? report.expenseCents
                                  : report.incomeCents,
                            ),
                            style: theme.textTheme.headlineLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            type == MovementType.expense
                                ? 'Gastos pagados'
                                : 'Ingresos del período',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          CategoryDonut(
                            entries: type == MovementType.expense
                                ? report.expenseCategories
                                : report.incomeCategories,
                          ),
                          _categories(report, catalog, type),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Card.filled(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Flujo de caja',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          Usd.format(report.netCents),
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            _Legend(
                              label: '+ ${Usd.format(report.incomeCents)}',
                              color: _incomeColor,
                            ),
                            _Legend(
                              label: '− ${Usd.format(report.expenseCents)}',
                              color: _expenseColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _MonthlyChart(months: report.months),
                        const SizedBox(height: 8),
                        Text(
                          'Ingresos menos gastos del período. El saldo bancario puede ser distinto.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                IncomeTrend(data: _model.incomeTrend),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _error(String text, VoidCallback? retry) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Reintentar')),
      ],
    ),
  );

  Widget _categories(
    DashboardReport report,
    CatalogsViewModel? catalog,
    MovementType type,
  ) {
    final expense = type == MovementType.expense;
    final entries = expense
        ? report.expenseCategories
        : report.incomeCategories;
    final total = expense ? report.expenseCents : report.incomeCents;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          expense
              ? 'Sin gastos pagados en este período.'
              : 'Sin ingresos en este período.',
        ),
      );
    }
    return Column(
      children: [
        for (final (index, entry) in entries.indexed)
          Builder(
            builder: (context) {
              final category =
                  catalog?.category(entry.category) ?? entry.category;
              final ratio = entry.amountCents / total;
              return Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color:
                                categoryChartColors[index %
                                        categoryChartColors.length]
                                    .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            category.emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            category.label,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Usd.format(entry.amountCents),
                                textAlign: TextAlign.end,
                              ),
                              Text(
                                '${(ratio * 100).toStringAsFixed(1)}%',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label:
                          '${category.label}: ${Usd.format(entry.amountCents)}, ${(ratio * 100).toStringAsFixed(1)} por ciento',
                      child: LinearProgressIndicator(
                        value: ratio,
                        color:
                            categoryChartColors[index %
                                categoryChartColors.length],
                        backgroundColor: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.05),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.months});
  final List<MonthlyTotal> months;

  @override
  Widget build(BuildContext context) {
    final maximum = months.fold<int>(
      0,
      (value, month) =>
          math.max(value, math.max(month.incomeCents, month.expenseCents)),
    );
    if (maximum == 0) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text('Sin ingresos ni gastos para graficar.'),
      );
    }
    final scaledLabel = MediaQuery.textScalerOf(context).scale(12);
    final minimumCellWidth = 104.0 * math.max(1.0, scaledLabel / 12);
    return Column(
      children: [
        const Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            _Legend(label: 'Ingresos', color: _incomeColor),
            _Legend(label: 'Gastos', color: _expenseColor),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: math.max(256.0, 196 + scaledLabel * 3),
          child: CustomPaint(
            painter: _BarGridPainter(
              Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => ListView.builder(
                key: ValueKey('${months.first.month}:${months.last.month}'),
                scrollDirection: Axis.horizontal,
                itemCount: months.length,
                itemBuilder: (context, index) {
                  final month = months[index];
                  final label =
                      '${_months[month.month.month - 1]} ${month.month.year}';
                  return SizedBox(
                    width: months.length < 4
                        ? math.max(
                            minimumCellWidth,
                            constraints.maxWidth / months.length,
                          )
                        : minimumCellWidth,
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _bar(
                              month.incomeCents,
                              maximum,
                              _incomeColor,
                              '$label, ingresos',
                            ),
                            _bar(
                              month.expenseCents,
                              maximum,
                              _expenseColor,
                              '$label, gastos',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const Text(
          'Toca una barra para ver su importe.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _bar(int cents, int maximum, Color color, String label) => Tooltip(
    triggerMode: TooltipTriggerMode.tap,
    message: '$label: ${Usd.format(cents)}',
    child: Semantics(
      label: '$label: ${Usd.format(cents)}',
      child: SizedBox(
        width: 44,
        height: 184,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: 20,
            height: cents == 0 ? 2 : math.max(2, cents / maximum * 176),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BarGridPainter extends CustomPainter {
  const _BarGridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final y in [8.0, 96.0, 184.0]) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BarGridPainter oldDelegate) => color != oldDelegate.color;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Flexible(child: Text(label)),
    ],
  );
}
