import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Creates a [type] category, or edits [existing]: name, icon and color.
/// Returns the category's id once saved.
Future<String?> showCategoryForm(
  BuildContext context, {
  required TransactionType type,
  Category? existing,
}) => showGlassSheet<String>(
  context,
  title: existing == null ? 'New category' : 'Edit category',
  builder: (_) => _CategoryForm(type: type, existing: existing),
);

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({required this.type, this.existing});

  final TransactionType type;
  final Category? existing;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  late String _name = widget.existing?.name ?? '';
  late String _iconKey = widget.existing?.iconKey ?? 'other';
  late CategoryColor _color = widget.existing?.color ?? CategoryColor.teal;
  bool _showErrors = false;
  bool _saving = false;

  String? get _nameError {
    final name = _name.trim();
    if (name.isEmpty) return 'Name it, e.g. Groceries or Rent';
    final taken = context
        .read<LedgerCubit>()
        .state
        .categoriesFor(widget.type)
        .any(
          (c) =>
              c.id != widget.existing?.id &&
              c.name.toLowerCase() == name.toLowerCase(),
        );
    return taken ? 'You already have a category with this name' : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_nameError != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    final id = widget.existing?.id ?? const Uuid().v4();
    await context.read<LedgerCubit>().saveCategory(
      Category(
        id: id,
        name: _name.trim(),
        type: widget.type,
        iconKey: _iconKey,
        color: _color,
      ),
    );
    unawaited(AppHaptics.success());
    if (mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final preview = Category(
      id: 'preview',
      name: _name,
      type: widget.type,
      iconKey: _iconKey,
      color: _color,
    );

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryTile.forCategory(preview, size: 52),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppTextField(
                  hint: 'Category name',
                  maxLength: 30,
                  initialValue: _name,
                  error: _showErrors ? _nameError : null,
                  onChanged: (v) => setState(() => _name = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Color', style: styles.headline),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final color in CategoryColor.values)
                Semantics(
                  selected: color == _color,
                  child: PressableScale(
                    onPressed: () => setState(() => _color = color),
                    semanticLabel: color.name,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color.value,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color == _color
                              ? colors.label
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Icon', style: styles.headline),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final key in AppIcons.categoryKeys)
                Semantics(
                  selected: key == _iconKey,
                  child: PressableScale(
                    onPressed: () => setState(() => _iconKey = key),
                    semanticLabel: 'Icon $key',
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: key == _iconKey
                            ? _color.value.withValues(alpha: 0.18)
                            : colors.backgroundElevated,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: key == _iconKey
                              ? _color.value
                              : colors.separator,
                        ),
                      ),
                      child: Icon(
                        AppIcons.category(key),
                        size: 20,
                        color: key == _iconKey ? _color.value : colors.label,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Save category',
            expanded: true,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
