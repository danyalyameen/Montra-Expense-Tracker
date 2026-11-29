import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/engagement/presentation/success_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// "How much do you want to spend?" for one category and month, with an
/// optional alert when spending reaches a share of the limit.
class CreateBudgetPage extends StatefulWidget {
  const CreateBudgetPage({required this.month, super.key});

  final DateTime month;

  @override
  State<CreateBudgetPage> createState() => _CreateBudgetPageState();
}

class _CreateBudgetPageState extends State<CreateBudgetPage> {
  final String _id = const Uuid().v4();
  String _amountText = '';
  String? _categoryId;
  bool _alert = true;
  double _alertPercent = 80;
  bool _showErrors = false;
  bool _saving = false;

  static const List<Color> _gradient = [Color(0xFF14B8A6), Color(0xFF0B7A6B)];

  Currency get _currency => context.read<CurrencyCubit>().state.currency;

  String? get _amountError {
    final amount = Money.tryParse(_amountText, _currency);
    if (_amountText.trim().isEmpty) return 'Enter an amount';
    if (amount == null || !amount.isPositive) return 'Enter a valid amount';
    return null;
  }

  String? _categoryError(LedgerState ledger) {
    if (_categoryId == null) return 'Choose a category';
    final duplicate = ledger
        .budgetsForMonth(widget.month)
        .any((b) => b.categoryId == _categoryId);
    return duplicate ? 'This category already has a budget this month' : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final cubit = context.read<LedgerCubit>();
    if (_amountError != null || _categoryError(cubit.state) != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    await cubit.repository.saveBudget(
      Budget(
        id: _id,
        categoryId: _categoryId!,
        limit: Money.tryParse(_amountText, _currency)!,
        month: monthOf(widget.month),
        alertPercent: _alert ? _alertPercent.round() : null,
      ),
    );
    if (!mounted) return;
    context.track(AnalyticsEvent.budgetCreated);
    final navigator = Navigator.of(context, rootNavigator: true);
    final month = widget.month;
    final name = cubit.state.categoryById(_categoryId)?.name;
    final canMore =
        context.read<ProCubit>().state.isPro ||
        cubit.state.budgetsForMonth(month).length < FreeLimits.budgetsPerMonth;
    context.pop();
    unawaited(
      showSuccess(
        navigator,
        kind: SuccessKind.budgetCreated,
        name: name,
        moreLabel: canMore ? 'Set another budget' : 'Set more budgets with Pro',
        onMore: (c) async {
          final count = c.read<LedgerCubit>().state.budgetsForMonth(month);
          if (!await ensurePro(
                c,
                withinFree: count.length < FreeLimits.budgetsPerMonth,
                source: 'budget_success',
              ) ||
              !c.mounted) {
            return;
          }
          unawaited(c.push(AppRoutes.createBudget(month)));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final colors = context.colors;
    final styles = context.textStyles;
    const white = Color(0xFFFFFFFF);
    final amountStyle = styles.amountLarge.copyWith(color: white, fontSize: 56);
    final symbol = NumberFormat.simpleCurrency(name: _currency.code)
        .currencySymbol;
    final category = ledger.categoryById(_categoryId);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _gradient.last,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _gradient,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const GlassTopBar(
                      title: 'Create budget',
                      foreground: white,
                      transparent: true,
                    ),
                    const Spacer(),
                    ResponsiveContent(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          AppSpacing.xxl,
                          AppSpacing.sm,
                          AppSpacing.xxl,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'How much do you want to spend in '
                              '${DateFormat.MMMM().format(widget.month)}?',
                              style: styles.title3.copyWith(
                                color: white.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  symbol,
                                  style: amountStyle.copyWith(fontSize: 40),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: TextField(
                                    onChanged: (v) =>
                                        setState(() => _amountText = v),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp('[0-9.,]'),
                                      ),
                                    ],
                                    cursorColor: white,
                                    style: amountStyle,
                                    decoration: InputDecoration.collapsed(
                                      hintText: '0',
                                      hintStyle: amountStyle.copyWith(
                                        color: white.withValues(alpha: 0.45),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_showErrors && _amountError != null)
                              Text(
                                _amountError!,
                                style: styles.footnote.copyWith(color: white),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: colors.background,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(32),
                        ),
                      ),
                      child: ResponsiveContent(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.xs,
                            AppSpacing.xxl,
                            AppSpacing.xs,
                            bottom + AppSpacing.lg,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              PickerField(
                                label: 'Category',
                                value: category?.name,
                                leading: category == null
                                    ? null
                                    : CategoryTile.forCategory(
                                        category,
                                        size: 34,
                                      ),
                                error: _showErrors
                                    ? _categoryError(ledger)
                                    : null,
                                onTap: () async {
                                  final id = await showCategoryPicker(
                                    context,
                                    categories: ledger.topCategoriesFor(
                                      TransactionType.expense,
                                    ),
                                    selectedId: _categoryId,
                                    subcategories: false,
                                  );
                                  if (id != null) {
                                    setState(() => _categoryId = id);
                                  }
                                },
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Receive alert',
                                          style: styles.headline,
                                        ),
                                        Text(
                                          'Get a warning when spending '
                                          'reaches a share of the budget.',
                                          style: styles.footnote,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: _alert,
                                    onChanged: (v) =>
                                        setState(() => _alert = v),
                                  ),
                                ],
                              ),
                              if (_alert)
                                Row(
                                  children: [
                                    Expanded(
                                      child: Slider(
                                        value: _alertPercent,
                                        min: 50,
                                        max: 100,
                                        divisions: 10,
                                        label: '${_alertPercent.round()}%',
                                        onChanged: (v) =>
                                            setState(() => _alertPercent = v),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 48,
                                      child: Text(
                                        '${_alertPercent.round()}%',
                                        textAlign: TextAlign.end,
                                        style: styles.headline,
                                      ),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: AppSpacing.xl),
                              AppButton(
                                label: 'Continue',
                                expanded: true,
                                loading: _saving,
                                onPressed: _save,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
