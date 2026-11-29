import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_colors.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// A tappable field that opens a picker: leading visual, the chosen value
/// (or a placeholder), a chevron, and an error line.
class PickerField extends StatelessWidget {
  const PickerField({
    required this.label,
    required this.onTap,
    this.value,
    this.leading,
    this.error,
    super.key,
  });

  final String label;
  final String? value;
  final Widget? leading;
  final String? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final hasError = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PressableScale(
          onPressed: onTap,
          pressedScale: 0.985,
          semanticLabel: value == null ? label : '$label, $value',
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            decoration: _fieldDecoration(colors, hasError: hasError),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Text(
                    value ?? label,
                    style: styles.body.copyWith(
                      color: value == null
                          ? colors.labelSecondary
                          : colors.label,
                    ),
                  ),
                ),
                Icon(AppIcons.dropdown, size: 20, color: colors.labelSecondary),
              ],
            ),
          ),
        ),
        if (hasError) FieldError(error!),
      ],
    );
  }
}

/// A [PickerField] that opens the system date picker.
class DateField extends StatelessWidget {
  const DateField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.error,
    super.key,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PickerField(
      label: label,
      value: value == null ? null : DateFormat.yMMMd().format(value!),
      error: error,
      leading: Icon(AppIcons.calendar, color: colors.accent, size: 22),
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: firstDate ?? DateTime(now.year - 5),
          lastDate: lastDate ?? DateTime(now.year + 30),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// Text input styled like [PickerField].
class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.hint,
    required this.onChanged,
    this.initialValue,
    this.error,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.sentences,
    this.maxLength,
    this.obscure = false,
    super.key,
  });

  final String hint;
  final ValueChanged<String> onChanged;

  /// Hides what is typed (passwords).
  final bool obscure;
  final String? initialValue;
  final String? error;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: _fieldDecoration(colors, hasError: error != null),
          child: TextFormField(
            initialValue: initialValue,
            onChanged: onChanged,
            keyboardType: keyboardType,
            textCapitalization: textCapitalization,
            maxLength: maxLength,
            obscureText: obscure,
            autocorrect: !obscure,
            enableSuggestions: !obscure,
            style: context.textStyles.body,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: context.textStyles.body.copyWith(
                color: colors.labelSecondary,
              ),
              border: InputBorder.none,
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.lg,
              ),
            ),
          ),
        ),
        if (error != null) FieldError(error!),
      ],
    );
  }
}

class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.lg, top: AppSpacing.xs),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: context.textStyles.footnote.copyWith(
            color: context.colors.expense,
          ),
        ),
      ),
    );
  }
}

BoxDecoration _fieldDecoration(AppColors colors, {required bool hasError}) =>
    BoxDecoration(
      color: colors.backgroundElevated,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      border: Border.all(
        color: hasError ? colors.expense : colors.separator,
        width: hasError ? 1.5 : 1,
      ),
    );
