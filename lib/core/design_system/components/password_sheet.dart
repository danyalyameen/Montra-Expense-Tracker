import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for the password of a locked file. It opens the file on the phone
/// only and is never saved. `null` if the user cancels.
Future<String?> showPasswordSheet(
  BuildContext context, {
  required String fileName,
  required bool wrong,
}) {
  var text = '';
  return showGlassSheet<String>(
    context,
    title: 'This file is protected',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          wrong
              ? 'That password did not open $fileName. Try again.'
              : 'Enter the password for $fileName. It is used only to open '
                    'the file on your phone and is not saved.',
          textAlign: TextAlign.center,
          style: sheetContext.textStyles.subheadline,
        ),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          hint: 'Password',
          obscure: true,
          textCapitalization: TextCapitalization.none,
          onChanged: (v) => text = v,
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          label: 'Open',
          expanded: true,
          onPressed: () => Navigator.of(sheetContext).pop(text),
        ),
      ],
    ),
  );
}
