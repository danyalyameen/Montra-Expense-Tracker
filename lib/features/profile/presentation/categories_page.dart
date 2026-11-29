import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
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
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Every category, expense and income: rename, recolor, change the icon,
/// add your own, and delete the ones nothing uses.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  TransactionType _type = TransactionType.expense;

  Future<void> _actions(Category category) async {
    final cubit = context.read<LedgerCubit>();
    final uses = cubit.state.categoryUses(category.id);
    final action = await showGlassSheet<String>(
      context,
      title: category.name,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.edit,
            title: 'Edit',
            onTap: () => Navigator.of(sheetContext).pop('edit'),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Delete',
            subtitle: uses == 0
                ? null
                : 'Used $uses ${uses == 1 ? 'time' : 'times'}, so it '
                      'cannot be deleted. Rename it instead.',
            onTap: uses == 0
                ? () => Navigator.of(sheetContext).pop('delete')
                : null,
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'edit':
        await showCategoryForm(context, type: _type, existing: category);
      case 'delete':
        if (await cubit.deleteCategory(category.id)) {
          unawaited(AppHaptics.success());
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final categories = ledger.categoriesFor(_type);
    final styles = context.textStyles;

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
            for (final category in categories)
              GroupedRow(
                key: ValueKey(category.id),
                leading: CategoryTile.forCategory(category),
                title: category.name,
                trailing: Text(
                  '${ledger.categoryUses(category.id)}',
                  style: styles.footnote,
                ),
                showChevron: true,
                onTap: () => _actions(category),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(
            'The number is how many transactions, budgets and recurring '
            'payments use each category.',
            style: styles.caption.copyWith(
              color: context.colors.labelSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
