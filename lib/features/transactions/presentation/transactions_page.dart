import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/transactions_filter_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Every transaction, a month at a time, with filter and sort, grouped by
/// day like the original app.
class TransactionsPage extends StatelessWidget {
  const TransactionsPage({this.now, super.key});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TransactionsFilterCubit(now: now),
      child: _TransactionsView(now: now),
    );
  }
}

class _TransactionsView extends StatelessWidget {
  const _TransactionsView({this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final filter = context.watch<TransactionsFilterCubit>().state;
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final inMonth = ledger.transactionsInMonth(filter.month);
    final visible = filter.apply(inMonth);
    final totals = ledger.totalsForMonth(filter.month, currency);
    final colors = context.colors;

    return PageScaffold(
      title: 'Transactions',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassIconButton(
            icon: AppIcons.search,
            semanticLabel: 'Search',
            onPressed: () => context.push(AppRoutes.search),
          ),
          const SizedBox(width: AppSpacing.sm),
          Stack(
            clipBehavior: Clip.none,
            children: [
              GlassIconButton(
                icon: AppIcons.filter,
                semanticLabel: filter.isFiltered ? 'Filter, active' : 'Filter',
                onPressed: () => _showFilterSheet(context, filter),
              ),
              if (filter.isFiltered)
                Positioned(
                  right: 2,
                  top: 2,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.background, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      children: [
        MonthSwitcher(
          month: filter.month,
          now: now,
          onChanged: context.read<TransactionsFilterCubit>().showMonth,
        ),
        const SizedBox(height: AppSpacing.lg),
        _MonthSummary(totals: totals),
        const SizedBox(height: AppSpacing.md),
        _ReportBanner(
          onTap: () => context.push(AppRoutes.report(filter.month)),
        ),
        if (visible.isEmpty)
          EmptyState(
            icon: AppIcons.transactions,
            title: inMonth.isEmpty
                ? 'Nothing this month'
                : 'No matching transactions',
            message: inMonth.isEmpty
                ? 'Transactions you add will show up here.'
                : 'Try a different filter.',
            action: filter.isFiltered
                ? AppButton(
                    label: 'Clear filter',
                    variant: AppButtonVariant.tonal,
                    onPressed: context.read<TransactionsFilterCubit>().reset,
                  )
                : ledger.transactions.isEmpty
                ? AppButton(
                    label: 'Import transactions',
                    icon: AppIcons.restore,
                    onPressed: () => context.push(ImportPage.route),
                  )
                : null,
          )
        else
          GroupedTransactionList(
            transactions: visible,
            ledger: ledger,
            now: now,
            onTap: (t) => context.push(AppRoutes.transactionDetails(t.id)),
          ),
      ],
    );
  }

  Future<void> _showFilterSheet(
    BuildContext context,
    TransactionsFilter current,
  ) async {
    final cubit = context.read<TransactionsFilterCubit>();
    final result = await showGlassSheet<(TransactionType?, TransactionSort)>(
      context,
      title: 'Filter transactions',
      builder: (_) => _FilterSheet(initial: current),
    );
    if (result != null) cubit.apply(type: result.$1, sort: result.$2);
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.totals});

  final PeriodTotals totals;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    Widget cell(TransactionType type, Widget amount) => Expanded(
      child: Row(
        children: [
          CategoryTile(
            icon: type.icon,
            color: type.color(context.colors),
            size: 36,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label, style: styles.caption),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: amount,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          cell(
            TransactionType.income,
            AmountText(totals.income, colorBySign: true, showPlusSign: true),
          ),
          const SizedBox(width: AppSpacing.md),
          cell(
            TransactionType.expense,
            AmountText(-totals.expense, colorBySign: true),
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final TransactionsFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TransactionType? _type = widget.initial.type;
  late TransactionSort _sort = widget.initial.sort;

  static const Map<TransactionSort, String> _sortLabels = {
    TransactionSort.newest: 'Newest',
    TransactionSort.oldest: 'Oldest',
    TransactionSort.highest: 'Highest',
    TransactionSort.lowest: 'Lowest',
  };

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Filter by', style: styles.headline),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _Chip(
              label: 'All',
              selected: _type == null,
              onTap: () => setState(() => _type = null),
            ),
            for (final type in TransactionType.values)
              _Chip(
                label: type.label,
                selected: _type == type,
                onTap: () => setState(() => _type = type),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text('Sort by', style: styles.headline),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final MapEntry(key: sort, value: label) in _sortLabels.entries)
              _Chip(
                label: label,
                selected: _sort == sort,
                onTap: () => setState(() => _sort = sort),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Reset',
                variant: AppButtonVariant.tonal,
                expanded: true,
                onPressed: () =>
                    Navigator.of(context).pop((null, TransactionSort.newest)),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: AppButton(
                label: 'Apply',
                expanded: true,
                onPressed: () => Navigator.of(context).pop((_type, _sort)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: selected
                ? colors.accent.withValues(alpha: 0.14)
                : colors.backgroundElevated,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: selected ? colors.accent : colors.separator,
            ),
          ),
          child: ExcludeSemantics(
            child: Text(
              label,
              style: context.textStyles.callout.copyWith(
                color: selected ? colors.accent : colors.label,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "See your financial report", the entry point from the original app.
class _ReportBanner extends StatelessWidget {
  const _ReportBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PressableScale(
      onPressed: onTap,
      semanticLabel: 'See your financial report',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: colors.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.lg),
        ),
        child: Row(
          children: [
            Icon(AppIcons.report, color: colors.accent, size: 22),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'See your financial report',
                style: context.textStyles.callout.copyWith(
                  color: colors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(AppIcons.forward, color: colors.accent, size: 20),
          ],
        ),
      ),
    );
  }
}
