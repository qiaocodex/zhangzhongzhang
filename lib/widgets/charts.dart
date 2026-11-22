import 'dart:math';

import 'package:flutter/material.dart';

class ChartSlice {
  final String label;
  final double value;
  final Color color;

  const ChartSlice({
    required this.label,
    required this.value,
    required this.color,
  });
}

class DonutChart extends StatelessWidget {
  final List<ChartSlice> slices;
  final double size;
  final String centerLabel;
  final String centerValue;

  const DonutChart({
    super.key,
    required this.slices,
    this.size = 168,
    required this.centerLabel,
    required this.centerValue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = slices.fold<double>(0, (sum, s) => sum + s.value);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _DonutPainter(
              slices: slices,
              trackColor: theme.colorScheme.surfaceContainerHighest,
              total: total,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                centerValue,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<ChartSlice> slices;
  final Color trackColor;
  final double total;

  _DonutPainter({
    required this.slices,
    required this.trackColor,
    required this.total,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.13;
    final radius = (size.width - stroke) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);
    if (total <= 0) return;

    final active = slices.where((s) => s.value > 0).toList();
    var start = -pi / 2;
    final gap = active.length > 1 ? 0.035 : 0.0;
    for (final s in active) {
      final sweep = (s.value / total) * 2 * pi;
      if (sweep <= gap) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = s.color;
      canvas.drawArc(rect, start + gap / 2, sweep - gap, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.total != total ||
      oldDelegate.slices.length != slices.length ||
      oldDelegate.trackColor != trackColor;
}

class ChartLegendRow extends StatelessWidget {
  final List<ChartSlice> slices;
  final List<String> values;
  final int maxItems;

  const ChartLegendRow({
    super.key,
    required this.slices,
    required this.values,
    this.maxItems = 6,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = slices.take(maxItems).toList();
    return Wrap(
      spacing: 14,
      runSpacing: 10,
      children: [
        for (var i = 0; i < items.length; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: items[i].color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(items[i].label, style: theme.textTheme.bodySmall),
              const SizedBox(width: 4),
              Text(
                i < values.length ? values[i] : '',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class MonthlyBar {
  final String label;
  final double income;
  final double expense;

  const MonthlyBar({
    required this.label,
    required this.income,
    required this.expense,
  });
}

class GroupedBarChart extends StatelessWidget {
  final List<MonthlyBar> bars;
  final double height;
  final String Function(double) format;

  const GroupedBarChart({
    super.key,
    required this.bars,
    this.height = 200,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _GroupedBarPainter(
          bars: bars,
          incomeColor: const Color(0xFF12B76A),
          expenseColor: theme.colorScheme.primary,
          gridColor: theme.colorScheme.outlineVariant,
          labelColor: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          format: format,
        ),
      ),
    );
  }
}

class _GroupedBarPainter extends CustomPainter {
  final List<MonthlyBar> bars;
  final Color incomeColor;
  final Color expenseColor;
  final Color gridColor;
  final Color labelColor;
  final String Function(double) format;

  _GroupedBarPainter({
    required this.bars,
    required this.incomeColor,
    required this.expenseColor,
    required this.gridColor,
    required this.labelColor,
    required this.format,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 6.0;
    const rightPad = 6.0;
    const topPad = 18.0;
    const bottomPad = 24.0;
    final chartHeight = size.height - topPad - bottomPad;
    final chartWidth = size.width - leftPad - rightPad;
    if (bars.isEmpty || chartHeight <= 0) return;

    var maxValue = 1.0;
    for (final b in bars) {
      maxValue = max(maxValue, max(b.income, b.expense));
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + chartHeight * i / 3;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
    }

    final groupWidth = chartWidth / bars.length;
    final barWidth = min(14.0, groupWidth * 0.24);
    final radius = Radius.circular(barWidth / 2);

    for (var i = 0; i < bars.length; i++) {
      final bar = bars[i];
      final centerX = leftPad + groupWidth * i + groupWidth / 2;
      final incomeHeight = chartHeight * (bar.income / maxValue);
      final expenseHeight = chartHeight * (bar.expense / maxValue);

      void drawBar(double value, double barHeight, Color color, double dx) {
        if (value <= 0) return;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            dx,
            topPad + chartHeight - barHeight,
            barWidth,
            max(barHeight, 3),
          ),
          radius,
        );
        canvas.drawRRect(rect, Paint()..color = color);
      }

      drawBar(bar.income, incomeHeight, incomeColor, centerX - barWidth - 2);
      drawBar(bar.expense, expenseHeight, expenseColor, centerX + 2);

      final tp = TextPainter(
        text: TextSpan(
          text: bar.label,
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: groupWidth);
      tp.paint(
        canvas,
        Offset(centerX - tp.width / 2, size.height - bottomPad + 8),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GroupedBarPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.expenseColor != expenseColor;
}

class DailyPaceChart extends StatelessWidget {
  final List<double> dailyExpenses;
  final double? budget;
  final String Function(double) format;
  final double height;

  const DailyPaceChart({
    super.key,
    required this.dailyExpenses,
    required this.format,
    this.budget,
    this.height = 180,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _DailyPacePainter(
          dailyExpenses: dailyExpenses,
          budget: budget,
          lineColor: theme.colorScheme.primary,
          gridColor: theme.colorScheme.outlineVariant,
          labelColor: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          budgetColor: const Color(0xFFF59E0B),
          format: format,
        ),
      ),
    );
  }
}

class _DailyPacePainter extends CustomPainter {
  final List<double> dailyExpenses;
  final double? budget;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;
  final Color budgetColor;
  final String Function(double) format;

  _DailyPacePainter({
    required this.dailyExpenses,
    required this.budget,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
    required this.budgetColor,
    required this.format,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (dailyExpenses.isEmpty) return;
    const leftPad = 8.0;
    const rightPad = 8.0;
    const topPad = 14.0;
    const bottomPad = 22.0;
    final w = size.width - leftPad - rightPad;
    final h = size.height - topPad - bottomPad;
    if (w <= 0 || h <= 0) return;

    final cumulative = <double>[];
    var sum = 0.0;
    for (final v in dailyExpenses) {
      sum += v;
      cumulative.add(sum);
    }
    final maxValue = max(max(sum, budget ?? 0), 1) * 1.12;

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = topPad + h * i / 2;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        grid,
      );
    }

    double xFor(int i) => leftPad + (w * i / max(1, cumulative.length - 1));
    double yFor(double v) => topPad + h - (h * v / maxValue);

    if (budget != null && budget! > 0) {
      final y = yFor(budget!);
      final dashPaint = Paint()
        ..color = budgetColor
        ..strokeWidth = 1.3;
      var x = leftPad;
      while (x < size.width - rightPad) {
        canvas.drawLine(
          Offset(x, y),
          Offset(min(x + 5, size.width - rightPad), y),
          dashPaint,
        );
        x += 9;
      }
      final tp = TextPainter(
        text: TextSpan(
          text: format(budget!),
          style: TextStyle(color: budgetColor, fontSize: 9),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width - rightPad - tp.width, y - 13));
    }

    final linePath = Path()..moveTo(xFor(0), yFor(cumulative[0]));
    for (var i = 1; i < cumulative.length; i++) {
      linePath.lineTo(xFor(i), yFor(cumulative[i]));
    }

    final fillPath = Path.from(linePath)
      ..lineTo(xFor(cumulative.length - 1), topPad + h)
      ..lineTo(xFor(0), topPad + h)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.26),
            lineColor.withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, w, h)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = lineColor,
    );

    final lastX = xFor(cumulative.length - 1);
    final lastY = yFor(cumulative.last);
    canvas.drawCircle(Offset(lastX, lastY), 4, Paint()..color = lineColor);
    canvas.drawCircle(Offset(lastX, lastY), 2, Paint()..color = Colors.white);

    final label = TextPainter(
      text: TextSpan(
        text: '1',
        style: TextStyle(color: labelColor, fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(leftPad, size.height - bottomPad + 6));

    final midLabel = TextPainter(
      text: TextSpan(
        text: '${(dailyExpenses.length / 2).ceil()}',
        style: TextStyle(color: labelColor, fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    midLabel.paint(
      canvas,
      Offset(leftPad + w / 2 - midLabel.width / 2, size.height - bottomPad + 6),
    );

    final endLabel = TextPainter(
      text: TextSpan(
        text: '${dailyExpenses.length}',
        style: TextStyle(color: labelColor, fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    endLabel.paint(
      canvas,
      Offset(
        size.width - rightPad - endLabel.width,
        size.height - bottomPad + 6,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _DailyPacePainter oldDelegate) =>
      oldDelegate.dailyExpenses != dailyExpenses ||
      oldDelegate.budget != budget;
}

class ProgressLine extends StatelessWidget {
  final double value; // 0..1+
  final Color color;
  final double height;

  const ProgressLine({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final over = value > 1;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        valueColor: AlwaysStoppedAnimation(
          over ? const Color(0xFFF04438) : color,
        ),
      ),
    );
  }
}
