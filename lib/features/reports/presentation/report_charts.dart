import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/reports/domain/report_data.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Short axis labels without the currency symbol ("58K"), so they never
/// wrap; the currency is clear from the rest of the report.
String _compact(num majorUnits) => NumberFormat.compact().format(majorUnits);

/// Axis label, hiding the topmost one so it never collides with the chart.
Widget _axisLabel(double value, TitleMeta meta, TextStyle style) =>
    value >= meta.max
    ? const SizedBox.shrink()
    : SideTitleWidget(
        meta: meta,
        child: Text(
          _compact(value),
          style: style,
          maxLines: 1,
          softWrap: false,
        ),
      );

/// A round gridline step (1, 2, 2.5 or 5 × 10ⁿ) giving about three lines,
/// so the axis reads "50K, 100K, 150K" rather than "58.3K, 117K".
double _niceStep(double max) {
  final raw = max / 3;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0]) {
    if (m * magnitude >= raw) return m * magnitude;
  }
  return 10 * magnitude;
}

/// Room above the last round gridline, so the tallest bar never touches
/// the top edge.
double _axisMax(double max, double step) =>
    (max / step).ceil() * step + step * 0.25;

double _major(Money m) => m.minorUnits / m.currency.minorUnitsPerMajor;

/// Income and expense side by side for each of the last months; the report
/// month is fully saturated, the rest are muted.
class CashFlowChart extends StatelessWidget {
  const CashFlowChart({required this.flows, super.key});

  final List<MonthFlow> flows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    var maxY = 0.0;
    for (final f in flows) {
      maxY = math.max(maxY, math.max(_major(f.income), _major(f.expense)));
    }
    if (maxY == 0) maxY = 1;
    final step = _niceStep(maxY);

    return SizedBox(
      height: 200,
      child: BarChart(
        BarChartData(
          maxY: _axisMax(maxY, step),
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: colors.separator, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: step,
                getTitlesWidget: (value, meta) =>
                    _axisLabel(value, meta, styles.caption),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    DateFormat.MMM().format(flows[value.toInt()].month),
                    style: styles.caption,
                  ),
                ),
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => colors.backgroundElevated,
              tooltipBorderRadius: BorderRadius.circular(12),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final flow = flows[groupIndex];
                final money = rodIndex == 0 ? flow.income : flow.expense;
                return BarTooltipItem(
                  '${rodIndex == 0 ? 'Income' : 'Expense'}\n',
                  styles.caption,
                  children: [
                    TextSpan(
                      text: money.format(),
                      style: styles.footnote.copyWith(
                        color: rodIndex == 0 ? colors.income : colors.expense,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          barGroups: [
            for (var i = 0; i < flows.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 4,
                barRods: [
                  BarChartRodData(
                    toY: _major(flows[i].income),
                    width: 10,
                    color: colors.income.withValues(
                      alpha: i == flows.length - 1 ? 1 : 0.4,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  BarChartRodData(
                    toY: _major(flows[i].expense),
                    width: 10,
                    color: colors.expense.withValues(
                      alpha: i == flows.length - 1 ? 1 : 0.4,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
          ],
        ),
        duration: Motion.of(context, const Duration(milliseconds: 450)),
        curve: Motion.curve,
      ),
    );
  }
}

/// Donut of spending by category with a legend showing each share of the
/// total. Touching a slice or a legend row highlights it.
class CategoryDonut extends StatefulWidget {
  const CategoryDonut({
    required this.categories,
    required this.total,
    super.key,
  });

  final List<CategoryShare> categories;
  final Money total;

  @override
  State<CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<CategoryDonut> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final slices = widget.categories;

    Color colorOf(CategoryShare s) =>
        s.category?.color.value ?? colors.labelTertiary;

    return Column(
      children: [
        SizedBox(
          height: 210,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 66,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      final index =
                          response?.touchedSection?.touchedSectionIndex;
                      if (!event.isInterestedForInteractions) return;
                      setState(
                        () => _touched = index == null || index < 0
                            ? null
                            : index,
                      );
                    },
                  ),
                  sections: [
                    for (var i = 0; i < slices.length; i++)
                      PieChartSectionData(
                        value: slices[i].amount.minorUnits.toDouble(),
                        color: colorOf(slices[i]).withValues(
                          alpha: _touched == null || _touched == i ? 1 : 0.35,
                        ),
                        radius: _touched == i ? 30 : 24,
                        showTitle: false,
                      ),
                  ],
                ),
                duration: Motion.of(context, const Duration(milliseconds: 400)),
                curve: Motion.curve,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _touched == null
                        ? 'Total spent'
                        : slices[_touched!].category?.name ?? 'Other',
                    style: styles.footnote,
                  ),
                  SizedBox(
                    width: 120,
                    child: Center(
                      child: AmountText(
                        _touched == null
                            ? widget.total
                            : slices[_touched!].amount,
                        style: styles.headline.copyWith(
                          fontFeatures: styles.amount.fontFeatures,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (var i = 0; i < slices.length; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _touched = _touched == i ? null : i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                children: [
                  if (slices[i].category case final c?)
                    CategoryTile.forCategory(c, size: 34)
                  else
                    CategoryTile(
                      icon: AppIcons.category('other'),
                      color: colors.labelTertiary,
                      size: 34,
                    ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slices[i].category?.name ?? 'Uncategorised',
                          style: styles.callout.copyWith(
                            fontWeight: _touched == i
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 4,
                            child: LayoutBuilder(
                              builder: (context, c) => Stack(
                                children: [
                                  Container(color: colors.separator),
                                  Container(
                                    width: c.maxWidth * slices[i].share,
                                    color: colorOf(slices[i]),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(slices[i].share * 100).round()}%',
                      textAlign: TextAlign.end,
                      style: styles.footnote.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.label,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    width: 96,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AmountText(
                        slices[i].amount,
                        style: styles.footnote,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Running total of spending this month against last month by the same
/// day, so overspending shows up early.
class SpendingPaceChart extends StatelessWidget {
  const SpendingPaceChart({
    required this.current,
    required this.previous,
    super.key,
  });

  final List<Money> current;
  final List<Money> previous;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final days = math.max(previous.length, current.length);
    var maxY = 1.0;
    for (final m in [...current, ...previous]) {
      maxY = math.max(maxY, _major(m));
    }

    final step = _niceStep(maxY);

    List<FlSpot> spots(List<Money> values) => [
      for (var i = 0; i < values.length; i++)
        FlSpot(i + 1.0, _major(values[i])),
    ];

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minX: 1,
          maxX: days.toDouble(),
          minY: 0,
          maxY: _axisMax(maxY, step),
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: colors.separator, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: step,
                getTitlesWidget: (value, meta) =>
                    _axisLabel(value, meta, styles.caption),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 7,
                reservedSize: 24,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text('${value.toInt()}', style: styles.caption),
                ),
              ),
            ),
          ),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots(previous),
              isCurved: true,
              preventCurveOverShooting: true,
              color: colors.labelTertiary,
              barWidth: 2,
              dashArray: const [5, 5],
              dotData: const FlDotData(show: false),
            ),
            LineChartBarData(
              spots: spots(current),
              isCurved: true,
              preventCurveOverShooting: true,
              color: colors.accent,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors.accent.withValues(alpha: 0.28),
                    colors.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ],
        ),
        duration: Motion.of(context, const Duration(milliseconds: 450)),
        curve: Motion.curve,
      ),
    );
  }
}
