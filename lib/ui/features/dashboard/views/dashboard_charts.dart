import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/income_trend.dart';
import 'package:monedario/domain/models/dashboard_report.dart';
import 'package:monedario/ui/core/theme.dart';

const categoryChartColors = [
  AppColors.bougainvillea,
  AppColors.soap,
  AppColors.primary,
  AppColors.pixieland,
  AppColors.airCastle,
  AppColors.transfer,
  AppColors.guardianAngel,
  Color(0xFF83719D),
];

class CategoryDonut extends StatelessWidget {
  const CategoryDonut({super.key, required this.entries});

  final List<CategoryTotal> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox(height: 24);
    final total = entries.fold<int>(0, (sum, entry) => sum + entry.amountCents);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Semantics(
        label:
            'Distribución por categoría. ${entries.length} categorías. Los importes se detallan debajo.',
        image: true,
        child: Center(
          child: SizedBox.square(
            dimension: 256,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(entries),
                    tween: Tween(begin: 0, end: 1),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) => CustomPaint(
                      painter: _DonutPainter(entries, total, progress),
                    ),
                  ),
                ),
                if (MediaQuery.textScalerOf(context).scale(1) <= 1.3)
                  Padding(
                    padding: const EdgeInsets.all(64),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.donut_small_rounded,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          size: 24,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${entries.length}',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'categorías',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.entries, this.total, this.progress);
  final List<CategoryTotal> entries;
  final int total;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) return;
    final radius = math.min(size.width, size.height) / 2;
    final stroke = radius * 0.3;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius - stroke / 2 - 4,
    );
    var start = -math.pi / 2;
    for (final (index, entry) in entries.indexed) {
      final sweep = entry.amountCents / total * math.pi * 2 * progress;
      final color = categoryChartColors[index % categoryChartColors.length];
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      canvas.drawArc(
        rect.deflate(stroke * 0.32),
        start,
        sweep,
        false,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.09)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.36,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) =>
      oldDelegate.entries != entries ||
      oldDelegate.total != total ||
      oldDelegate.progress != progress;
}

class IncomeTrend extends StatelessWidget {
  const IncomeTrend({super.key, required this.data});
  final IncomeTrendData data;

  @override
  Widget build(BuildContext context) {
    final range = data.range;
    final total = data.totalCents;
    final duration = range.endExclusive.difference(range.start).inDays;
    final points = [
      for (final point in data.points)
        Offset(
          point.date.difference(range.start).inDays / duration,
          point.cents.toDouble(),
        ),
    ];
    final theme = Theme.of(context);
    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ingresos',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              Usd.format(total),
              style: theme.textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Acumulado del período',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            if (total == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text('Sin ingresos para graficar.'),
              )
            else
              Semantics(
                image: true,
                label:
                    'Ingresos acumulados: ${Usd.format(total)} en el período seleccionado.',
                child: SizedBox(
                  height: 160,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _IncomePainter(
                      points,
                      total,
                      theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 24,
              runSpacing: 8,
              children: [
                Text(
                  '${range.start.day}/${range.start.month}/${range.start.year}',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  '${range.endInclusive.day}/${range.endInclusive.month}/${range.endInclusive.year}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomePainter extends CustomPainter {
  _IncomePainter(this.points, this.total, this.gridColor);
  final List<Offset> points;
  final int total;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const color = AppColors.income;
    final chart = Rect.fromLTWH(
      2,
      8,
      math.max(0, size.width - 8),
      size.height - 16,
    );
    for (var i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(
        Offset(chart.left, y),
        Offset(chart.right, y),
        Paint()..color = gridColor,
      );
    }
    Offset position(Offset point) => Offset(
      chart.left + point.dx * chart.width,
      chart.bottom - point.dy / total * chart.height,
    );
    final path = Path()..moveTo(chart.left, chart.bottom);
    // Step changes represent actual income dates, without interpolated earnings.
    var previous = position(points.first);
    for (final point in points.skip(1)) {
      final next = position(point);
      path.lineTo(next.dx, previous.dy);
      path.lineTo(next.dx, next.dy);
      previous = next;
    }
    final fill = Path.from(path)
      ..lineTo(chart.right, chart.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x30507D71), Color(0x00507D71)],
        ).createShader(chart),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(previous, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_IncomePainter oldDelegate) => true;
}
