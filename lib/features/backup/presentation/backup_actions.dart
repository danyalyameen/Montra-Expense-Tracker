import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/core/sharing/file_sharer.dart';
import 'package:expense_tracker/features/backup/domain/backup_codec.dart';
import 'package:expense_tracker/features/home/presentation/home_wallet_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Saves everything to one file through the share sheet (Files, Drive,
/// email...), so a new phone or a reinstall never means starting over.
Future<void> backUp(BuildContext context, {DateTime? now}) async {
  final files = context.read<FileSharer>();
  final settings = context.read<SettingsStore>();
  final at = now ?? DateTime.now();
  final backup = Backup(
    snapshot: context.read<LedgerCubit>().state.snapshot,
    settings: {
      for (final key in SettingsKeys.backedUp) key: ?settings.read(key),
    },
    createdAt: at,
  );
  try {
    await files.shareText(
      fileName: BackupCodec.fileName(at),
      content: BackupCodec.encode(backup),
      mimeType: 'application/json',
    );
    if (context.mounted) {
      context.track(AnalyticsEvent.backupCreated);
      AppToast.show(context, 'Backup saved');
    }
  } on Object {
    if (context.mounted) {
      await _tell(context, 'Could not back up', 'Please try again.');
    }
  }
}

/// Opens a backup file, says what it holds, and replaces everything on
/// this phone with it once the user confirms.
Future<void> restoreBackup(BuildContext context) async {
  final files = context.read<FileSharer>();
  final String? text;
  try {
    text = await files.pickText(extensions: const ['json']);
  } on Object {
    if (context.mounted) {
      await _tell(context, 'Could not open the file', 'Please try again.');
    }
    return;
  }
  if (text == null || !context.mounted) return;

  final Backup backup;
  try {
    backup = BackupCodec.decode(text);
  } on BackupFormatException catch (error) {
    if (context.mounted) {
      await _tell(context, 'Cannot restore this file', error.message);
    }
    return;
  }

  final s = backup.snapshot;
  final count = s.transactions.length;
  if (!context.mounted) return;
  final confirmed = await showGlassSheet<bool>(
    context,
    title: 'Restore this backup?',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'From ${DateFormat.yMMMd().add_jm().format(backup.createdAt)}: '
          '$count ${count == 1 ? 'transaction' : 'transactions'}, '
          '${s.wallets.length} wallets, ${s.recurring.length} recurring '
          'payments, ${s.goals.length} goals and ${s.debts.length} debts.',
          textAlign: TextAlign.center,
          style: sheetContext.textStyles.subheadline,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Everything on this phone now is replaced by the backup.',
          textAlign: TextAlign.center,
          style: sheetContext.textStyles.subheadline.copyWith(
            color: sheetContext.colors.expense,
            fontWeight: FontWeight.w600,
          ),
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
                label: 'Restore',
                expanded: true,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  await context.read<LedgerCubit>().replaceAll(s);
  if (!context.mounted) return;
  _applySettings(context, backup.settings);
  context.track(AnalyticsEvent.backupRestored);
  unawaited(AppHaptics.success());
  await _tell(
    context,
    'Backup restored',
    '$count ${count == 1 ? 'transaction is' : 'transactions are'} back.',
  );
}

void _applySettings(BuildContext context, Map<String, String> settings) {
  final theme = ThemeMode.values.asNameMap()[settings[SettingsKeys.themeMode]];
  if (theme != null) context.read<ThemeModeCubit>().select(theme);
  final currency = Currency.tryParse(settings[SettingsKeys.currency] ?? '');
  if (currency != null) context.read<CurrencyCubit>().select(currency);
  final privacy = settings[SettingsKeys.privacyMode];
  if (privacy != null) {
    context.read<PrivacyModeCubit>().set(hidden: privacy == 'true');
  }
  // The wallets came back with the backup, so its Home choice still fits.
  context.read<HomeWalletCubit>().select(settings[SettingsKeys.homeWallet]);
}

Future<void> _tell(BuildContext context, String title, String message) =>
    showGlassSheet<void>(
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
