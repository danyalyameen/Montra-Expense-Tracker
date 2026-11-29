import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/planning/presentation/planning_ui.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Money lent to and borrowed from people, what is still owed, and when.
class DebtsSection extends StatelessWidget {
  const DebtsSection({this.now, super.key});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final today = now ?? DateTime.now();
    final colors = context.colors;
    final styles = context.textStyles;

    if (ledger.debts.isEmpty) {
      return EmptyState(
        icon: AppIcons.debt,
        title: 'No debts tracked',
        message:
            'Lent money to a friend or borrowed some? Keep track of who '
            'owes what, and of every repayment.',
        action: AppButton(
          label: 'Add a debt',
          onPressed: () => showDebtForm(context),
        ),
      );
    }

    final totals = ledger.debtTotals(currency);
    final open = [
      for (final d in ledger.debts)
        if (!ledger.debtSettled(d)) d,
    ]..sort((a, b) => (a.dueDate ?? a.date).compareTo(b.dueDate ?? b.date));
    final settled = [
      for (final d in ledger.debts)
        if (ledger.debtSettled(d)) d,
    ];

    Widget total(String label, Money amount, Color color) => Expanded(
      child: GlassSurface(
        borderRadius: BorderRadius.circular(AppRadii.xl),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: styles.footnote),
            const SizedBox(height: AppSpacing.xxs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AmountText(
                amount,
                style: styles.title3.copyWith(
                  color: color,
                  fontFeatures: styles.amount.fontFeatures,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            total('Owed to you', totals.owedToMe, colors.income),
            const SizedBox(width: AppSpacing.md),
            total('You owe', totals.iOwe, colors.expense),
          ],
        ),
        if (open.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          GroupedSection(
            header: 'Open',
            children: [
              for (final debt in open)
                _DebtRow(debt: debt, ledger: ledger, now: today),
            ],
          ),
        ],
        if (settled.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          GroupedSection(
            header: 'Settled',
            children: [
              for (final debt in settled)
                _DebtRow(debt: debt, ledger: ledger, now: today),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: 'Add a debt',
          icon: AppIcons.add,
          variant: AppButtonVariant.tonal,
          expanded: true,
          onPressed: () => showDebtForm(context),
        ),
      ],
    );
  }
}

class _DebtRow extends StatelessWidget {
  const _DebtRow({required this.debt, required this.ledger, required this.now});

  final Debt debt;
  final LedgerState ledger;
  final DateTime now;

  Future<void> _actions(BuildContext context) async {
    final cubit = context.read<LedgerCubit>();
    final remaining = ledger.debtRemaining(debt);
    final lent = debt.direction == DebtDirection.lent;
    final action = await showGlassSheet<String>(
      context,
      title: debt.person,
      builder: (sheetContext) => GroupedSection(
        children: [
          if (remaining.isPositive) ...[
            GroupedRow(
              icon: AppIcons.add,
              title: lent ? 'Record money received' : 'Record a repayment',
              onTap: () => Navigator.of(sheetContext).pop('pay'),
            ),
            GroupedRow(
              icon: AppIcons.paid,
              title: 'Mark as settled',
              onTap: () => Navigator.of(sheetContext).pop('settle'),
            ),
          ],
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Delete',
            onTap: () => Navigator.of(sheetContext).pop('delete'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'pay':
        final amount = await showAmountSheet(
          context,
          title: lent
              ? 'Received from ${debt.person}'
              : 'Paid to ${debt.person}',
          actionLabel: 'Save',
          currency: debt.amount.currency,
          max: remaining,
        );
        if (amount != null) {
          await cubit.recordDebtPayment(debt.id, amount);
          unawaited(AppHaptics.success());
        }
      case 'settle':
        await cubit.recordDebtPayment(debt.id, remaining);
        unawaited(AppHaptics.success());
      case 'delete':
        await cubit.deleteDebt(debt.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remaining = ledger.debtRemaining(debt);
    final settled = remaining.isZero;
    final lent = debt.direction == DebtDirection.lent;
    final due = debt.dueDate;
    final overdue =
        !settled &&
        due != null &&
        due.isBefore(DateTime(now.year, now.month, now.day));

    final subtitle = settled
        ? (lent ? 'Paid you back in full' : 'You paid back in full')
        : due == null
        ? '${lent ? 'Lent' : 'Borrowed'} on ${DateFormat.MMMd().format(debt.date)}'
        : '${lent ? 'Lent' : 'Borrowed'}, ${dueLabelInline(due, now)}';

    return GroupedRow(
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: (lent ? colors.income : colors.expense).withValues(
            alpha: 0.14,
          ),
        ),
        child: Text(
          debt.person.trim().isEmpty
              ? '?'
              : debt.person.trim()[0].toUpperCase(),
          style: context.textStyles.headline.copyWith(
            color: lent ? colors.income : colors.expense,
          ),
        ),
      ),
      title: debt.person,
      subtitle: overdue
          ? 'Overdue since ${DateFormat.MMMd().format(due)}'
          : subtitle,
      trailing: AmountText(
        settled ? debt.amount : remaining,
        style: context.textStyles.amount.copyWith(
          color: settled
              ? colors.labelSecondary
              : lent
              ? colors.income
              : colors.expense,
        ),
      ),
      onTap: () => _actions(context),
    );
  }
}

Future<void> showDebtForm(BuildContext context) async {
  final count = context.read<LedgerCubit>().state.debts.length;
  if (!await ensurePro(
        context,
        withinFree: count < FreeLimits.debts,
        source: 'debts',
      ) ||
      !context.mounted) {
    return;
  }
  await showGlassSheet<void>(
    context,
    title: 'New debt',
    builder: (_) => const _DebtForm(),
  );
}

class _DebtForm extends StatefulWidget {
  const _DebtForm();

  @override
  State<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends State<_DebtForm> {
  DebtDirection _direction = DebtDirection.lent;
  String _person = '';
  String _amount = '';
  String _note = '';
  DateTime _date = DateTime.now();
  DateTime? _dueDate;
  bool _showErrors = false;
  bool _saving = false;

  Currency get _currency => context.read<CurrencyCubit>().state.currency;

  String? get _personError => _person.trim().isEmpty ? 'Who is it with?' : null;

  String? get _amountError {
    final amount = Money.tryParse(_amount, _currency);
    return amount == null || !amount.isPositive ? 'Enter an amount' : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_personError != null || _amountError != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    await context.read<LedgerCubit>().saveDebt(
      Debt(
        id: const Uuid().v4(),
        person: _person.trim(),
        direction: _direction,
        amount: Money.tryParse(_amount, _currency)!,
        date: _date,
        dueDate: _dueDate,
        note: _note.trim(),
      ),
    );
    if (mounted) context.track(AnalyticsEvent.debtCreated);
    unawaited(AppHaptics.success());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl<DebtDirection>(
            segments: const [
              (DebtDirection.lent, 'I lent'),
              (DebtDirection.borrowed, 'I borrowed'),
            ],
            selected: _direction,
            onChanged: (d) => setState(() => _direction = d),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: _direction == DebtDirection.lent
                ? 'Lent to'
                : 'Borrowed from',
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            error: _showErrors ? _personError : null,
            onChanged: (v) => setState(() => _person = v),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Amount (${_currency.code})',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textCapitalization: TextCapitalization.none,
            error: _showErrors ? _amountError : null,
            onChanged: (v) => setState(() => _amount = v),
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            label: 'Date',
            value: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            label: 'Due date (optional)',
            value: _dueDate,
            onChanged: (d) => setState(() => _dueDate = d),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Note (optional)',
            maxLength: 120,
            onChanged: (v) => setState(() => _note = v),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Save',
            expanded: true,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
