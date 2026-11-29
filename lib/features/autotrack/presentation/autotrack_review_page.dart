import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Payments Tilly recorded on its own that still need a category. Picking
/// one teaches Tilly that merchant, so next time it is filled in.
class AutoTrackReviewPage extends StatelessWidget {
  const AutoTrackReviewPage({super.key});

  Future<void> _pickCategory(BuildContext context, LedgerTransaction t) async {
    final cubit = context.read<AutoTrackCubit>();
    final ledger = context.read<LedgerCubit>().state;
    final id = await showCategoryPicker(
      context,
      categories: ledger.topCategoriesFor(t.type),
      selectedId: t.categoryId,
      type: t.type,
    );
    if (id == null || !context.mounted) return;
    await cubit.categorize(t.id, categoryId: id);
    if (context.mounted) AppToast.show(context, 'Saved. Tilly will remember');
  }

  Future<void> _more(BuildContext context, LedgerTransaction t) async {
    final cubit = context.read<AutoTrackCubit>();
    final action = await showGlassSheet<String>(
      context,
      title: t.note,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.tag,
            title: 'Choose category',
            onTap: () => Navigator.of(sheetContext).pop('category'),
          ),
          GroupedRow(
            icon: AppIcons.edit,
            title: 'Add a note',
            onTap: () => Navigator.of(sheetContext).pop('note'),
          ),
          GroupedRow(
            icon: AppIcons.check,
            title: 'Keep as it is',
            onTap: () => Navigator.of(sheetContext).pop('keep'),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Not a payment, delete it',
            onTap: () => Navigator.of(sheetContext).pop('discard'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'category':
        await _pickCategory(context, t);
      case 'note':
        final note = await _askNote(context, t.note);
        if (note != null && note.isNotEmpty) await cubit.setNote(t.id, note);
      case 'keep':
        await cubit.keep(t.id);
      case 'discard':
        await cubit.discard(t.id);
        if (context.mounted) AppToast.show(context, 'Deleted');
    }
  }

  Future<String?> _askNote(BuildContext context, String current) {
    var text = current;
    return showGlassSheet<String>(
      context,
      title: 'Note',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            hint: 'What was it for?',
            initialValue: current,
            maxLength: 120,
            onChanged: (v) => text = v,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Save',
            expanded: true,
            onPressed: () => Navigator.of(sheetContext).pop(text.trim()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final review = context.watch<AutoTrackCubit>().state.review;
    final ledger = context.watch<LedgerCubit>().state;
    final items = ledger.transactions
        .where((t) => review.containsKey(t.id))
        .toList();
    final styles = context.textStyles;

    return DetailScaffold(
      title: 'Review payments',
      children: [
        if (items.isEmpty)
          const EmptyState(
            icon: AppIcons.paid,
            title: 'All caught up',
            message: 'New payments from your linked bank apps appear here.',
          )
        else ...[
          Text(
            'Tap a payment to choose its category or add a note. Tilly '
            'remembers the category for that place next time.',
            style: styles.subheadline,
          ),
          const SizedBox(height: AppSpacing.lg),
          GroupedSection(
            children: [
              for (final t in items)
                GroupedRow(
                  key: ValueKey(t.id),
                  leading: _leading(context, ledger, t),
                  title: t.note,
                  subtitle:
                      '${ledger.categoryById(t.categoryId)?.name ?? 'No category'}'
                      ' · ${DateFormat.MMMd().add_jm().format(t.occurredAt)}',
                  trailing: t.type == TransactionType.income
                      ? AmountText(
                          t.amount,
                          colorBySign: true,
                          showPlusSign: true,
                        )
                      : AmountText(-t.amount, colorBySign: true),
                  onTap: () => unawaited(_more(context, t)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _leading(
    BuildContext context,
    LedgerState ledger,
    LedgerTransaction t,
  ) {
    final c = ledger.categoryById(t.categoryId);
    return c == null
        ? CategoryTile(
            icon: AppIcons.tag,
            color: context.colors.accent,
            size: 36,
          )
        : CategoryTile.forCategory(c, size: 36);
  }
}
