import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/category_form.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Grid of categories for [type]; returns the chosen category id.
/// Picks a category; with [type], the last choice creates a new one.
Future<String?> showCategoryPicker(
  BuildContext context, {
  required List<Category> categories,
  String? selectedId,
  TransactionType? type,
}) async {
  const newCategory = '\u0000new';
  final picked = await showGlassSheet<String>(
    context,
    title: 'Category',
    builder: (sheetContext) => SingleChildScrollView(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth > 420 ? 5 : 4;
          final width =
              (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
          return Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.lg,
            children: [
              for (final category in categories)
                SizedBox(
                  width: width,
                  child: _CategoryChoice(
                    category: category,
                    selected: category.id == selectedId,
                    onTap: () => Navigator.of(sheetContext).pop(category.id),
                  ),
                ),
              if (type != null)
                SizedBox(
                  width: width,
                  child: _NewCategoryChoice(
                    onTap: () => Navigator.of(sheetContext).pop(newCategory),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
  if (picked == newCategory) {
    return type != null && context.mounted
        ? showCategoryForm(context, type: type)
        : null;
  }
  return picked;
}

class _NewCategoryChoice extends StatelessWidget {
  const _NewCategoryChoice({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PressableScale(
      onPressed: onTap,
      semanticLabel: 'New category',
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.separator, width: 1.5),
            ),
            child: Icon(AppIcons.add, color: colors.accent),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'New',
            textAlign: TextAlign.center,
            style: context.textStyles.caption.copyWith(color: colors.accent),
          ),
        ],
      ),
    );
  }
}

class _CategoryChoice extends StatelessWidget {
  const _CategoryChoice({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: category.name,
        child: Column(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected
                      ? category.color.value
                      : const Color(0x00000000),
                  width: 2,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: CategoryTile.forCategory(category, size: 52),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ExcludeSemantics(
              child: Text(
                category.name,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: context.textStyles.caption.copyWith(
                  color: selected ? colors.label : colors.labelSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// List of wallets with balances; returns the chosen wallet id.
Future<String?> showWalletPicker(
  BuildContext context, {
  required LedgerState ledger,
  String? selectedId,
  String title = 'Wallet',
}) {
  return showGlassSheet<String>(
    context,
    title: title,
    builder: (sheetContext) => SingleChildScrollView(
      child: GroupedSection(
        children: [
          for (final wallet in ledger.wallets)
            GroupedRow(
              leading: CategoryTile(
                icon: wallet.type.icon,
                color: sheetContext.colors.accent,
                size: 36,
              ),
              title: wallet.name,
              trailing: wallet.id == selectedId
                  ? Icon(AppIcons.check, color: sheetContext.colors.accent)
                  : AmountText(ledger.walletBalance(wallet)),
              onTap: () => Navigator.of(sheetContext).pop(wallet.id),
            ),
        ],
      ),
    ),
  );
}
