import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/autotrack/presentation/ai_categories_row.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

enum ReviewTab { needsCategory, autoFilled }

/// Payments Tilly recorded on its own. "Needs category": nothing to go on.
/// "Auto-filled": Tilly chose the category (learned or guessed); a quick
/// check confirms it, and a confirmed guess is remembered.
class AutoTrackReviewPage extends StatefulWidget {
  const AutoTrackReviewPage({super.key, this.initialTab});

  final ReviewTab? initialTab;

  @override
  State<AutoTrackReviewPage> createState() => _AutoTrackReviewPageState();
}

class _AutoTrackReviewPageState extends State<AutoTrackReviewPage> {
  /// Chosen by the user; until then it follows what is waiting (payments
  /// can still be loading when the page opens from a notification).
  late ReviewTab? _tab = widget.initialTab;

  Future<void> _pickCategory(LedgerTransaction t) async {
    final cubit = context.read<AutoTrackCubit>();
    final ledger = context.read<LedgerCubit>().state;
    final id = await showCategoryPicker(
      context,
      categories: ledger.topCategoriesFor(t.type),
      selectedId: t.categoryId,
      type: t.type,
    );
    if (id == null || !mounted) return;
    await cubit.categorize(t.id, categoryId: id);
    if (mounted) AppToast.show(context, 'Saved. Tilly will remember');
  }

  Future<void> _actions(LedgerTransaction t, {required bool filled}) async {
    final cubit = context.read<AutoTrackCubit>();
    final action = await showGlassSheet<String>(
      context,
      title: t.note,
      builder: (sheetContext) => GroupedSection(
        children: [
          if (filled)
            GroupedRow(
              icon: AppIcons.check,
              title: 'Looks right',
              onTap: () => Navigator.of(sheetContext).pop('confirm'),
            ),
          GroupedRow(
            icon: AppIcons.tag,
            title: filled ? 'Change category' : 'Choose category',
            onTap: () => Navigator.of(sheetContext).pop('category'),
          ),
          GroupedRow(
            icon: AppIcons.edit,
            title: 'Add a note',
            onTap: () => Navigator.of(sheetContext).pop('note'),
          ),
          if (!filled)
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
    if (!mounted) return;
    switch (action) {
      case 'confirm':
        await cubit.confirm(t.id);
      case 'category':
        await _pickCategory(t);
      case 'note':
        final note = await _askNote(t.note);
        if (note != null && note.isNotEmpty) await cubit.setNote(t.id, note);
      case 'keep':
        await cubit.keep(t.id);
      case 'discard':
        await cubit.discard(t.id);
        if (mounted) AppToast.show(context, 'Deleted');
    }
  }

  Future<String?> _askNote(String current) {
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
    final state = context.watch<AutoTrackCubit>().state;
    final ledger = context.watch<LedgerCubit>().state;
    final needs = [
      for (final t in ledger.transactions)
        if (state.review.containsKey(t.id)) t,
    ];
    final filled = [
      for (final t in ledger.transactions)
        if (state.filled.containsKey(t.id)) t,
    ];
    final tab =
        _tab ??
        (needs.isEmpty && filled.isNotEmpty
            ? ReviewTab.autoFilled
            : ReviewTab.needsCategory);
    final showFilled = tab == ReviewTab.autoFilled;
    final items = showFilled ? filled : needs;
    final styles = context.textStyles;

    return DetailScaffold(
      title: 'Review payments',
      bottom: showFilled && filled.isNotEmpty
          ? AppButton(
              label: 'All look right',
              icon: AppIcons.check,
              expanded: true,
              onPressed: () async {
                await context.read<AutoTrackCubit>().confirmAll();
                if (context.mounted) AppToast.show(context, 'All confirmed');
              },
            )
          : null,
      children: [
        GlassSegmentedControl<ReviewTab>(
          segments: [
            (ReviewTab.needsCategory, 'Needs category (${needs.length})'),
            (ReviewTab.autoFilled, 'Auto-filled (${filled.length})'),
          ],
          selected: tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (!showFilled && needs.isNotEmpty) ...[
          const AiCategoriesRow(),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (items.isEmpty)
          EmptyState(
            icon: AppIcons.paid,
            title: 'All caught up',
            message: showFilled
                ? 'Payments Tilly fills in on its own appear here for a '
                      'quick check.'
                : 'New payments from your linked bank apps appear here.',
          )
        else ...[
          Text(
            showFilled
                ? 'Tilly chose these categories. Tap one to change it.'
                : 'Tap a payment to choose its category or add a note. '
                      'Tilly remembers the category for that place.',
            style: styles.subheadline,
          ),
          const SizedBox(height: AppSpacing.lg),
          GroupedSection(
            children: [
              for (final t in items)
                GroupedRow(
                  key: ValueKey(t.id),
                  leading: _leading(ledger, t),
                  title: t.note,
                  subtitle: [
                    ledger.categoryById(t.categoryId)?.name ?? 'No category',
                    if (showFilled)
                      switch ((state.filled[t.id] ?? '').split(':').first) {
                        'guessed' => 'guessed',
                        'ai' => 'AI',
                        _ => 'remembered',
                      },
                    DateFormat.MMMd().add_jm().format(t.occurredAt),
                  ].join(' · '),
                  trailing: t.type == TransactionType.income
                      ? AmountText(
                          t.amount,
                          colorBySign: true,
                          showPlusSign: true,
                        )
                      : AmountText(-t.amount, colorBySign: true),
                  onTap: () => unawaited(_actions(t, filled: showFilled)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _leading(LedgerState ledger, LedgerTransaction t) {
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
