import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/category_form.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Every category and subcategory, expense and income: add, rename,
/// recolor, change the icon, move under another category, and delete any
/// of them, moving what used it somewhere else first.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

enum _Action { edit, addSub, delete }

class _CategoriesPageState extends State<CategoriesPage> {
  TransactionType _type = TransactionType.expense;

  LedgerState get _ledger => context.read<LedgerCubit>().state;

  int _familyUses(String id) => _ledger
      .categoryFamily(id)
      .fold(0, (sum, c) => sum + _ledger.categoryUses(c));

  Future<void> _actions(Category category) async {
    final action = await showGlassSheet<_Action>(
      context,
      title: category.name,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.edit,
            title: 'Edit',
            onTap: () => Navigator.of(sheetContext).pop(_Action.edit),
          ),
          if (!category.isSubcategory)
            GroupedRow(
              icon: AppIcons.add,
              title: 'Add subcategory',
              onTap: () => Navigator.of(sheetContext).pop(_Action.addSub),
            ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Delete',
            onTap: () => Navigator.of(sheetContext).pop(_Action.delete),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _Action.edit:
        await showCategoryForm(context, type: _type, existing: category);
      case _Action.addSub:
        await showCategoryForm(context, type: _type, parentId: category.id);
      case _Action.delete:
        await _delete(category);
      case null:
        return;
    }
  }

  Future<void> _delete(Category category) async {
    final cubit = context.read<LedgerCubit>();
    final ledger = _ledger;
    final subs = ledger.subcategoriesOf(category.id).length;
    final uses = _familyUses(category.id);
    final parent = ledger.categoryById(category.parentId);

    if (!category.isSubcategory &&
        ledger.topCategoriesFor(category.type).length <= 1) {
      await _tell(
        'Keep at least one',
        'You need at least one ${category.type.name} category. Add another '
            'one first, then delete this.',
      );
      return;
    }

    final String? moveTo;
    if (uses == 0) {
      final also = subs == 0
          ? ''
          : ' and its $subs ${subs == 1 ? 'subcategory' : 'subcategories'}';
      if (!await _confirm(
        'Delete ${category.name}$also?',
        'Nothing uses it.',
      )) {
        return;
      }
      moveTo = null;
    } else if (parent != null) {
      // A subcategory's transactions simply go back to its main category.
      if (!await _confirm(
        'Delete ${category.name}?',
        'It is used $uses ${uses == 1 ? 'time' : 'times'}; those move to '
            '${parent.name}.',
      )) {
        return;
      }
      moveTo = parent.id;
    } else {
      moveTo = await showGlassSheet<String>(
        context,
        title: 'Delete ${category.name}?',
        builder: (_) => _MoveAndDelete(category: category, uses: uses),
      );
      if (moveTo == null) return;
    }

    if (await cubit.deleteCategory(category.id, moveTo: moveTo)) {
      unawaited(AppHaptics.success());
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showGlassSheet<bool>(
        context,
        title: title,
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: sheetContext.textStyles.subheadline,
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Cancel',
                    variant: AppButtonVariant.tonal,
                    expanded: true,
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppButton(
                    label: 'Delete',
                    expanded: true,
                    color: sheetContext.colors.expense,
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _tell(String title, String message) => showGlassSheet<void>(
    context,
    title: title,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: sheetContext.textStyles.subheadline,
        ),
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: 'OK',
          expanded: true,
          onPressed: () => Navigator.of(sheetContext).pop(),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final styles = context.textStyles;
    final colors = context.colors;

    Widget uses(String id) =>
        Text('${ledger.categoryUses(id)}', style: styles.footnote);

    return DetailScaffold(
      title: 'Categories',
      bottom: AppButton(
        label: 'New category',
        icon: AppIcons.add,
        expanded: true,
        onPressed: () => showCategoryForm(context, type: _type),
      ),
      children: [
        GlassSegmentedControl<TransactionType>(
          segments: const [
            (TransactionType.expense, 'Expense'),
            (TransactionType.income, 'Income'),
          ],
          selected: _type,
          onChanged: (t) => setState(() => _type = t),
        ),
        const SizedBox(height: AppSpacing.lg),
        GroupedSection(
          children: [
            for (final category in ledger.topCategoriesFor(_type)) ...[
              GroupedRow(
                key: ValueKey(category.id),
                leading: CategoryTile.forCategory(category),
                title: category.name,
                subtitle: switch (ledger.subcategoriesOf(category.id).length) {
                  0 => null,
                  1 => '1 subcategory',
                  final n => '$n subcategories',
                },
                trailing: uses(category.id),
                showChevron: true,
                onTap: () => _actions(category),
              ),
              for (final sub in ledger.subcategoriesOf(category.id))
                GroupedRow(
                  key: ValueKey(sub.id),
                  leading: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 24),
                    child: CategoryTile.forCategory(sub, size: 34),
                  ),
                  title: sub.name,
                  trailing: uses(sub.id),
                  showChevron: true,
                  onTap: () => _actions(sub),
                ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(
            'Tap a category to edit it, add a subcategory or delete it. The '
            'number is how many transactions, budgets and recurring payments '
            'use it.',
            style: styles.caption.copyWith(color: colors.labelSecondary),
          ),
        ),
      ],
    );
  }
}

/// Picks where a used category's transactions go before it is deleted.
class _MoveAndDelete extends StatefulWidget {
  const _MoveAndDelete({required this.category, required this.uses});

  final Category category;
  final int uses;

  @override
  State<_MoveAndDelete> createState() => _MoveAndDeleteState();
}

class _MoveAndDeleteState extends State<_MoveAndDelete> {
  String? _target;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final category = widget.category;
    final subs = ledger.subcategoriesOf(category.id).length;
    final target = ledger.categoryById(_target);
    final styles = context.textStyles;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${category.name}'
          '${subs == 0 ? '' : ' and its $subs ${subs == 1 ? 'subcategory' : 'subcategories'}'}'
          ' ${subs == 0 ? 'is' : 'are'} used ${widget.uses} '
          '${widget.uses == 1 ? 'time' : 'times'}. Choose where those go, '
          'so nothing is lost.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
        const SizedBox(height: AppSpacing.lg),
        PickerField(
          label: 'Move them to',
          value: target == null ? null : ledger.categoryPath(target.id),
          leading: target == null
              ? null
              : CategoryTile.forCategory(target, size: 34),
          onTap: () async {
            final id = await showCategoryPicker(
              context,
              categories: [
                for (final c in ledger.topCategoriesFor(category.type))
                  if (c.id != category.id) c,
              ],
              selectedId: _target,
            );
            if (id != null) setState(() => _target = id);
          },
        ),
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: 'Move and delete',
          expanded: true,
          color: context.colors.expense,
          onPressed: _target == null
              ? null
              : () => Navigator.of(context).pop(_target),
        ),
      ],
    );
  }
}
