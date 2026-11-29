import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/color_picker.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Presets offered in the color picker: the app's palette plus a few more.
final List<Color> categoryColorPresets = [
  for (final c in CategoryColor.values) c.value,
  const Color(0xFFEF4444),
  const Color(0xFFF97316),
  const Color(0xFFEAB308),
  const Color(0xFF84CC16),
  const Color(0xFF10B981),
  const Color(0xFF3B82F6),
  const Color(0xFFA855F7),
  const Color(0xFF78716C),
];

/// Creates a [type] category, or edits [existing]: name, icon, color, and
/// whether it is a subcategory of another. [parentId] starts a new one as a
/// subcategory. Returns the category's id once saved.
Future<String?> showCategoryForm(
  BuildContext context, {
  required TransactionType type,
  Category? existing,
  String? parentId,
}) => showGlassSheet<String>(
  context,
  title: existing != null
      ? 'Edit category'
      : parentId != null
      ? 'New subcategory'
      : 'New category',
  builder: (_) => _CategoryForm(
    type: type,
    existing: existing,
    parentId: parentId ?? existing?.parentId,
  ),
);

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({required this.type, this.existing, this.parentId});

  final TransactionType type;
  final Category? existing;
  final String? parentId;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  late String _name = widget.existing?.name ?? '';
  late String _iconKey = widget.existing?.iconKey ?? 'other';
  late String? _parentId = widget.parentId;
  late final CategoryColor _preset =
      widget.existing?.color ?? CategoryColor.teal;
  late Color _color = widget.existing?.tint ?? CategoryColor.teal.value;
  bool _showErrors = false;
  bool _saving = false;

  LedgerState get _ledger => context.read<LedgerCubit>().state;

  Category? get _parent => _ledger.categoryById(_parentId);

  /// A main category that already has subcategories stays a main one.
  bool get _canBeSubcategory =>
      widget.existing == null ||
      widget.existing!.isSubcategory ||
      _ledger.subcategoriesOf(widget.existing!.id).isEmpty;

  String? get _nameError {
    final name = _name.trim();
    if (name.isEmpty) return 'Name it, e.g. Groceries or Rent';
    final siblings = _parentId == null
        ? _ledger.topCategoriesFor(widget.type)
        : _ledger.subcategoriesOf(_parentId!);
    final taken = siblings.any(
      (c) =>
          c.id != widget.existing?.id &&
          c.name.toLowerCase() == name.toLowerCase(),
    );
    return taken ? 'You already have a category with this name' : null;
  }

  Future<void> _pickParent() async {
    final mains = [
      for (final c in _ledger.topCategoriesFor(widget.type))
        if (c.id != widget.existing?.id) c,
    ];
    const none = '';
    final picked = await showGlassSheet<String>(
      context,
      title: 'Main category',
      builder: (sheetContext) => SingleChildScrollView(
        child: GroupedSection(
          children: [
            GroupedRow(
              icon: AppIcons.tag,
              title: 'None, this is a main category',
              trailing: _parentId == null
                  ? Icon(AppIcons.check, color: sheetContext.colors.accent)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(none),
            ),
            for (final c in mains)
              GroupedRow(
                leading: CategoryTile.forCategory(c, size: 32),
                title: c.name,
                trailing: c.id == _parentId
                    ? Icon(AppIcons.check, color: sheetContext.colors.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(c.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      setState(() => _parentId = picked == none ? null : picked);
    }
  }

  Future<void> _pickColor() async {
    final picked = await showColorPicker(
      context,
      initial: _color,
      presets: categoryColorPresets,
    );
    if (picked != null) setState(() => _color = picked);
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
    final parent = _parent;
    // Subcategories wear their main category's color.
    final preset = parent?.color ?? _preset;
    final argb = parent != null ? parent.argb : _color.toARGB32();
    await context.read<LedgerCubit>().saveCategory(
      Category(
        id: id,
        name: _name.trim(),
        type: widget.type,
        iconKey: _iconKey,
        color: preset,
        parentId: parent?.id,
        argb: argb,
      ),
    );
    if (mounted && widget.existing == null) {
      context.track(AnalyticsEvent.categoryCreated, {'sub': parent != null});
    }
    unawaited(AppHaptics.success());
    if (mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    context.watch<LedgerCubit>();
    final parent = _parent;
    final tint = parent?.tint ?? _color;
    final preview = Category(
      id: 'preview',
      name: _name,
      type: widget.type,
      iconKey: _iconKey,
      color: _preset,
      argb: tint.toARGB32(),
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
                  hint: parent == null ? 'Category name' : 'Subcategory name',
                  maxLength: 30,
                  initialValue: _name,
                  error: _showErrors ? _nameError : null,
                  onChanged: (v) => setState(() => _name = v),
                ),
              ),
            ],
          ),
          if (_canBeSubcategory) ...[
            const SizedBox(height: AppSpacing.md),
            PickerField(
              label: 'Main category',
              value: parent?.name ?? 'None, this is a main category',
              leading: parent == null
                  ? null
                  : CategoryTile.forCategory(parent, size: 34),
              onTap: _pickParent,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (parent != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(
                'Uses the color of ${parent.name}.',
                style: styles.footnote,
              ),
            )
          else
            _ColorField(color: _color, onTap: _pickColor),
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
                            ? tint.withValues(alpha: 0.18)
                            : colors.backgroundElevated,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: key == _iconKey ? tint : colors.separator,
                        ),
                      ),
                      child: Icon(
                        AppIcons.category(key),
                        size: 20,
                        color: key == _iconKey ? tint : colors.label,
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

/// One tap opens the color picker; shows the color and its hex.
class _ColorField extends StatelessWidget {
  const _ColorField({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return PressableScale(
      onPressed: onTap,
      semanticLabel: 'Color, ${colorToHex(color)}',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: colors.backgroundElevated,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: colors.separator),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: colors.separator),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text('Color', style: styles.body)),
            Text(
              colorToHex(color),
              style: styles.callout.copyWith(color: colors.labelSecondary),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(AppIcons.palette, size: 18, color: colors.labelSecondary),
          ],
        ),
      ),
    );
  }
}
