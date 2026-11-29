import 'dart:io';

import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/password_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:expense_tracker/features/transactions/domain/pdf_receipt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// "Add receipt" on the add and edit form, like the original app's
/// attachment row; shows the photo once there is one.
class ReceiptField extends StatelessWidget {
  const ReceiptField({required this.path, required this.onChanged, super.key});

  final String? path;
  final ValueChanged<String?> onChanged;

  Future<void> _add(BuildContext context) async {
    final store = context.read<ReceiptStore>();
    final source = await showGlassSheet<ReceiptSource>(
      context,
      title: 'Add receipt',
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.camera,
            title: 'Take a photo',
            onTap: () => Navigator.of(sheetContext).pop(ReceiptSource.camera),
          ),
          GroupedRow(
            icon: AppIcons.gallery2,
            title: 'Choose from photos',
            onTap: () => Navigator.of(sheetContext).pop(ReceiptSource.gallery),
          ),
          GroupedRow(
            icon: AppIcons.attachment,
            title: 'Choose a file',
            subtitle: 'A PDF or image, even a password-protected PDF',
            onTap: () => Navigator.of(sheetContext).pop(ReceiptSource.file),
          ),
        ],
      ),
    );
    if (source == null || !context.mounted) return;
    final renderer = context.read<PdfPageRenderer>();
    String? picked;
    try {
      picked = await store.pick(source);
    } on Object {
      // Camera, photos or files refused: nothing to attach.
      return;
    }
    if (picked == null || !context.mounted) return;
    // Camera and photos are always images; only a picked file can be a PDF.
    if (source != ReceiptSource.file || !await isPdf(picked)) {
      onChanged(picked);
      return;
    }
    // A PDF receipt becomes an image of its first pages, opened once.
    final bytes = await File(picked).readAsBytes();
    final name = picked.split('/').last;
    String? password;
    while (context.mounted) {
      try {
        final pages = await renderer.render(bytes, password: password);
        if (pages.isEmpty) return;
        final jpeg = await compute(pagesToJpeg, pages);
        onChanged(await store.saveTemp(jpeg));
        return;
      } on PasswordRequired catch (e) {
        if (!context.mounted) return;
        password = await showPasswordSheet(
          context,
          fileName: name,
          wrong: e.wrong,
        );
        if (password == null) return;
      } on Object {
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final path = this.path;
    final decoration = BoxDecoration(
      color: colors.backgroundElevated,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      border: Border.all(color: colors.separator),
    );

    if (path == null) {
      return PressableScale(
        onPressed: () => _add(context),
        semanticLabel: 'Add receipt',
        child: Container(
          // Grows with large text instead of cutting it off.
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: decoration,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(AppIcons.attachment, size: 20, color: colors.labelSecondary),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  'Add receipt',
                  textAlign: TextAlign.center,
                  style: styles.body.copyWith(color: colors.labelSecondary),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: decoration,
      child: Row(
        children: [
          PressableScale(
            onPressed: () => showReceipt(context, path),
            semanticLabel: 'Open receipt',
            child: ReceiptThumbnail(path: path, size: 56),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text('Receipt added', style: styles.body)),
          GlassIconButton(
            icon: AppIcons.clear,
            semanticLabel: 'Remove receipt',
            onPressed: () => onChanged(null),
          ),
        ],
      ),
    );
  }
}

class ReceiptThumbnail extends StatelessWidget {
  const ReceiptThumbnail({required this.path, required this.size, super.key});

  final String path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Image.file(
        File(path),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: colors.backgroundElevated,
          child: Icon(AppIcons.attachment, color: colors.labelSecondary),
        ),
      ),
    );
  }
}

/// The receipt full screen, zoomable.
Future<void> showReceipt(BuildContext context, String path) =>
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: const Color(0xEE000000),
        pageBuilder: (context, _, _) => Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Center(
                      child: Semantics(
                        label: 'Receipt photo',
                        image: true,
                        child: Image.file(File(path)),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: GlassIconButton(
                    icon: AppIcons.clear,
                    semanticLabel: 'Close',
                    color: const Color(0xFFFFFFFF),
                    tint: const Color(0x33FFFFFF),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
