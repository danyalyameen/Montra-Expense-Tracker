import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// "Due today", "Tomorrow", "In 5 days", "Overdue by 2 days", or a date.
String dueLabel(DateTime due, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(due.year, due.month, due.day);
  final days = day.difference(today).inDays;
  if (days < -1) return 'Overdue by ${-days} days';
  if (days == -1) return 'Overdue since yesterday';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Tomorrow';
  if (days < 7) return 'In $days days';
  return DateFormat.MMMd().format(due);
}

/// [dueLabel] for the middle of a sentence: "in 3 days", "due today", but
/// dates keep their capital ("Dec 11").
String dueLabelInline(DateTime due, DateTime now) {
  final label = dueLabel(due, now);
  final isDate = label == DateFormat.MMMd().format(due);
  return isDate ? label : label.toLowerCase();
}

/// "Free trial ends today", "...tomorrow", "...in 5 days" or "...on Dec 2".
String trialLabel(DateTime end, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(end.year, end.month, end.day).difference(today).inDays;
  final when = switch (days) {
    <= 0 => 'today',
    1 => 'tomorrow',
    < 7 => 'in $days days',
    _ => 'on ${DateFormat.MMMd().format(end)}',
  };
  return 'Free trial ends $when';
}

String frequencyLabel(RecurringFrequency frequency, int interval) {
  final unit = switch (frequency) {
    RecurringFrequency.weekly => 'week',
    RecurringFrequency.monthly => 'month',
    RecurringFrequency.yearly => 'year',
  };
  if (interval == 1) {
    return switch (frequency) {
      RecurringFrequency.weekly => 'Weekly',
      RecurringFrequency.monthly => 'Monthly',
      RecurringFrequency.yearly => 'Yearly',
    };
  }
  return 'Every $interval ${unit}s';
}

/// Asks for one amount, e.g. "Add money" to a goal or a debt repayment.
Future<Money?> showAmountSheet(
  BuildContext context, {
  required String title,
  required String actionLabel,
  required Currency currency,
  Money? max,
}) {
  return showGlassSheet<Money>(
    context,
    title: title,
    builder: (_) =>
        _AmountForm(actionLabel: actionLabel, currency: currency, max: max),
  );
}

class _AmountForm extends StatefulWidget {
  const _AmountForm({
    required this.actionLabel,
    required this.currency,
    this.max,
  });

  final String actionLabel;
  final Currency currency;
  final Money? max;

  @override
  State<_AmountForm> createState() => _AmountFormState();
}

class _AmountFormState extends State<_AmountForm> {
  String _text = '';
  bool _showError = false;

  String? get _error {
    final amount = Money.tryParse(_text, widget.currency);
    if (amount == null || !amount.isPositive) return 'Enter an amount';
    final max = widget.max;
    if (max != null && amount.compareTo(max) > 0) {
      return 'That is more than the ${max.format()} left';
    }
    return null;
  }

  void _submit() {
    if (_error != null) {
      setState(() => _showError = true);
      unawaited(AppHaptics.error());
      return;
    }
    Navigator.of(context).pop(Money.tryParse(_text, widget.currency));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          hint: 'Amount in ${widget.currency.code}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textCapitalization: TextCapitalization.none,
          error: _showError ? _error : null,
          onChanged: (v) => setState(() => _text = v),
        ),
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: widget.actionLabel,
          expanded: true,
          onPressed: _submit,
        ),
      ],
    );
  }
}
