import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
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
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Grid of [categories] (main categories); returns the chosen id. A
/// category with subcategories opens them, with "All Food & Drinks" to pick the
/// main one. With [type], a New tile creates a category, or a subcategory
/// inside an opened one. [subcategories] `false` keeps to main categories,
/// e.g. for budgets.
Future<String?> showCategoryPicker(
  BuildContext context, {
  required List<Category> categories,
  String? selectedId,
  TransactionType? type,
  bool subcategories = true,
}) async {
  final picked = await showGlassSheet<String>(
    context,
    title: 'Category',
    builder: (_) => _CategoryPickerBody(
      categories: categories,
      selectedId: selectedId,
      canCreate: type != null,
      subcategories: subcategories,
    ),
  );
  if (picked == null || !picked.startsWith(_newPrefix)) return picked;
  if (type == null || !context.mounted) return null;
  final parentId = picked.substring(_newPrefix.length);
  return showCategoryForm(
    context,
    type: type,
    parentId: parentId.isEmpty ? null : parentId,
  );
}

/// Popped for "New": followed by the parent's id for a subcategory.
const String _newPrefix = '\u0000new:';

class _CategoryPickerBody extends StatefulWidget {
  const _CategoryPickerBody({
    required this.categories,
    required this.selectedId,
    required this.canCreate,
    required this.subcategories,
  });

  final List<Category> categories;
  final String? selectedId;
  final bool canCreate;
  final bool subcategories;

  @override
  State<_CategoryPickerBody> createState() => _CategoryPickerBodyState();
}

class _CategoryPickerBodyState extends State<_CategoryPickerBody> {
  Category? _open;

  @override
  void initState() {
    super.initState();
    // Reopen on the selected subcategory's main category.
    final selected = context.read<LedgerCubit>().state.categoryById(
      widget.selectedId,
    );
    if (widget.subcategories && (selected?.isSubcategory ?? false)) {
      _open = context.read<LedgerCubit>().state.categoryById(
        selected!.parentId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final open = _open;
    final selected = ledger.categoryById(widget.selectedId);

    Widget grid(List<Widget> tiles) => LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 420 ? 5 : 4;
        final width =
            (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.lg,
          children: [
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );

    final Widget body;
    if (open == null) {
      body = grid([
        for (final category in widget.categories)
          _CategoryChoice(
            category: category,
            selected:
                category.id == selected?.id ||
                (widget.subcategories && category.id == selected?.parentId),
            subcategoryCount: widget.subcategories
                ? ledger.subcategoriesOf(category.id).length
                : 0,
            onTap: () {
              if (widget.subcategories &&
                  ledger.subcategoriesOf(category.id).isNotEmpty) {
                setState(() => _open = category);
              } else {
                Navigator.of(context).pop(category.id);
              }
            },
          ),
        if (widget.canCreate)
          _NewCategoryChoice(
            onTap: () => Navigator.of(context).pop(_newPrefix),
          ),
      ]);
    } else {
      body = Column(
        key: ValueKey(open.id),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GlassIconButton(
                icon: AppIcons.back,
                semanticLabel: 'All categories',
                onPressed: () => setState(() => _open = null),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(open.name, style: context.textStyles.headline),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          grid([
            _CategoryChoice(
              category: open,
              label: 'All ${open.name}',
              selected: open.id == selected?.id,
              onTap: () => Navigator.of(context).pop(open.id),
            ),
            for (final sub in ledger.subcategoriesOf(open.id))
              _CategoryChoice(
                category: sub,
                selected: sub.id == selected?.id,
                onTap: () => Navigator.of(context).pop(sub.id),
              ),
            if (widget.canCreate)
              _NewCategoryChoice(
                onTap: () => Navigator.of(context).pop('$_newPrefix${open.id}'),
              ),
          ]),
        ],
      );
    }

    return SingleChildScrollView(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(open?.id), child: body),
      ),
    );
  }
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
    this.label,
    this.subcategoryCount = 0,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  /// Shown instead of the name, e.g. "All Food & Drinks".
  final String? label;

  /// How many subcategories open when tapped; shown as a small badge.
  final int subcategoryCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: subcategoryCount > 0
            ? '${label ?? category.name}, $subcategoryCount subcategories'
            : label ?? category.name,
        child: Column(
          children: [
            Badge.count(
              count: subcategoryCount,
              isLabelVisible: subcategoryCount > 0,
              backgroundColor: category.tint,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? category.tint : const Color(0x00000000),
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: CategoryTile.forCategory(category, size: 52),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ExcludeSemantics(
              child: Text(
                label ?? category.name,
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
