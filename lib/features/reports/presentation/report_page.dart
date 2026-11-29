import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:expense_tracker/features/reports/domain/report_data.dart';
import 'package:expense_tracker/features/reports/presentation/report_charts.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

/// The financial report: cash flow, where the money went, spending pace,
/// and where the balance is heading by the end of the month.
class ReportPage extends StatefulWidget {
  const ReportPage({this.initialMonth, this.now, super.key});

  final DateTime? initialMonth;
  final DateTime? now;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  late DateTime _month = monthOf(
    widget.initialMonth ?? widget.now ?? DateTime.now(),
  );

  @override
  void initState() {
    super.initState();
    context.track(AnalyticsEvent.reportViewed);
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final now = widget.now ?? DateTime.now();
    final report = ReportData.compute(
      ledger,
      month: _month,
      currency: currency,
      now: now,
    );
    final empty = report.transactionCount == 0;

    return DetailScaffold(
      title: 'Financial report',
      children: [
        MonthSwitcher(
          month: _month,
          now: now,
          onChanged: (m) async {
            // Free: this month's report. Pro: any month.
            final current = monthOf(now);
            if (!await ensurePro(
                  context,
                  withinFree: monthOf(m) == current,
                  source: 'reports',
                ) ||
                !mounted) {
              return;
            }
            setState(() => _month = monthOf(m));
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _Summary(report: report),
        const SizedBox(height: AppSpacing.xxl),
        _Card(
          title: 'Cash flow',
          subtitle: 'Income and expenses over the last six months',
          child: CashFlowChart(flows: report.cashFlow),
        ),
        if (report.forecast case final forecast?) ...[
          const SizedBox(height: AppSpacing.lg),
          _ForecastCard(forecast: forecast),
        ],
        if (empty)
          EmptyState(
            icon: AppIcons.report,
            title: 'No activity in ${DateFormat.MMMM().format(_month)}',
            message: 'Add income and expenses to see where your money goes.',
          )
        else ...[
          if (report.categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _Card(
              title: 'Where your money went',
              child: CategoryDonut(
                categories: report.categories,
                total: report.expense,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          _Card(
            title: 'Spending pace',
            subtitle: _paceText(report),
            child: Column(
              children: [
                SpendingPaceChart(
                  current: report.dailySpend,
                  previous: report.previousDailySpend,
                ),
                const SizedBox(height: AppSpacing.sm),
                const _Legend(),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _Insights(report: report, ledger: ledger),
        ],
      ],
    );
  }

  static String _paceText(ReportData report) {
    final pace = report.paceVsPreviousMonth;
    if (pace == null) return 'Running total of what you spent each day';
    final percent = (pace.abs() * 100).round();
    if (percent == 0) return 'Spending at the same pace as last month';
    return pace < 0
        ? 'You have spent $percent% less than by this point last month'
        : 'You have spent $percent% more than by this point last month';
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xxl),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: styles.title3)),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(subtitle!, style: styles.footnote),
          ],
          const SizedBox(height: AppSpacing.lg),
          child,
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report});

  final ReportData report;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final rate = report.savingsRate;

    Widget figure(TransactionType type, Money amount) => Expanded(
      child: Row(
        children: [
          CategoryTile(icon: type.icon, color: type.color(colors), size: 38),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label, style: styles.caption),
                AmountText(
                  amount,
                  style: styles.headline.copyWith(
                    fontFeatures: styles.amount.fontFeatures,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xxl),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Net cash flow', style: styles.subheadline),
          const SizedBox(height: AppSpacing.xxs),
          AmountText(
            report.net,
            colorBySign: true,
            showPlusSign: true,
            style: styles.amountLarge.copyWith(fontSize: 34),
          ),
          if (rate != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: (rate >= 0 ? colors.income : colors.expense).withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                rate >= 0
                    ? 'You kept ${(rate * 100).round()}% of your income'
                    : 'You spent ${(-rate * 100).round()}% more than you earned',
                style: styles.footnote.copyWith(
                  color: rate >= 0 ? colors.income : colors.expense,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              figure(TransactionType.income, report.income),
              const SizedBox(width: AppSpacing.md),
              figure(TransactionType.expense, report.expense),
            ],
          ),
        ],
      ),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.forecast});

  final CashFlowForecast forecast;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;

    Widget line(
      String label,
      Money amount, {
      required bool add,
      bool neutral = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: styles.subheadline)),
          AmountText(
            add ? amount : -amount,
            style: styles.callout.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: styles.amount.fontFeatures,
              color: neutral
                  ? colors.label
                  : amount.isZero
                  ? colors.labelSecondary
                  : add
                  ? colors.income
                  : colors.expense,
            ),
            showPlusSign: !neutral && add && amount.isPositive,
          ),
        ],
      ),
    );

    return _Card(
      title: 'End of month forecast',
      subtitle:
          'Where your balance is heading by '
          '${DateFormat.MMMd().format(forecast.endOfMonth)}, from your bills, '
          'expected income and everyday spending so far',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmountText(
            forecast.projectedBalance,
            colorBySign: forecast.projectedBalance.isNegative,
            style: styles.amountLarge.copyWith(fontSize: 34),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(height: 0.5, color: colors.separator),
          const SizedBox(height: AppSpacing.sm),
          line('Balance today', forecast.balanceNow, add: true, neutral: true),
          line('Expected income', forecast.expectedIncome, add: true),
          line('Upcoming bills', forecast.upcomingBills, add: false),
          line('Everyday spending', forecast.typicalSpending, add: false),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    Widget item(Color color, String label, {bool dashed = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 3,
          decoration: BoxDecoration(
            color: dashed ? null : color,
            border: dashed
                ? Border(top: BorderSide(color: color, width: 3))
                : null,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: styles.caption),
      ],
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        item(colors.accent, 'This month'),
        const SizedBox(width: AppSpacing.lg),
        item(colors.labelTertiary, 'Last month', dashed: true),
      ],
    );
  }
}

class _Insights extends StatelessWidget {
  const _Insights({required this.report, required this.ledger});

  final ReportData report;
  final LedgerState ledger;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final biggest = report.biggestExpense;
    final top = report.categories.isEmpty ? null : report.categories.first;

    Widget tile(String label, Widget value, {String? footnote}) => Expanded(
      child: GlassSurface(
        borderRadius: BorderRadius.circular(AppRadii.xl),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: styles.footnote),
            const SizedBox(height: AppSpacing.xs),
            value,
            if (footnote != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                footnote,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: styles.caption,
              ),
            ],
          ],
        ),
      ),
    );

    final valueStyle = styles.headline.copyWith(
      fontFeatures: styles.amount.fontFeatures,
    );
    return Column(
      children: [
        Row(
          children: [
            tile(
              'Average a day',
              AmountText(report.averageDailySpend, style: valueStyle),
            ),
            const SizedBox(width: AppSpacing.md),
            tile(
              'Transactions',
              Text('${report.transactionCount}', style: valueStyle),
            ),
          ],
        ),
        if (biggest != null || top != null) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (biggest != null)
                tile(
                  'Biggest expense',
                  AmountText(biggest.amount, style: valueStyle),
                  footnote: TransactionRow.titleFor(biggest, ledger),
                ),
              if (biggest != null && top != null)
                const SizedBox(width: AppSpacing.md),
              if (top != null)
                tile(
                  'Top category',
                  Text(
                    top.category?.name ?? 'Other',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: valueStyle,
                  ),
                  footnote: '${(top.share * 100).round()}% of spending',
                ),
            ],
          ),
        ],
      ],
    );
  }
}
