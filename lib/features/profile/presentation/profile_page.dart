import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_consent_cubit.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/core/security/app_lock_cubit.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/backup/presentation/backup_actions.dart';
import 'package:expense_tracker/features/engagement/presentation/rate_sheet.dart';
import 'package:expense_tracker/features/export/presentation/export_sheet.dart';
import 'package:expense_tracker/features/home/presentation/home_page.dart';
import 'package:expense_tracker/features/home/presentation/home_wallet_cubit.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:expense_tracker/features/reminders/presentation/daily_review_cubit.dart';
import 'package:expense_tracker/features/reminders/presentation/reminders_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/sync/presentation/cloud_sync_section.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The original app's Profile tab: who you are, your accounts (wallets) and
/// settings. Free users have no sign-in; Pro adds an account for sync.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  static String themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'Match system',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  static String currencySubtitle(CurrencyState state) => switch (state.source) {
    CurrencySource.detected => '${state.currency.name}, set for your region',
    CurrencySource.manual || CurrencySource.fallback => state.currency.name,
  };

  Future<void> _pickTheme(BuildContext context, ThemeMode current) async {
    final cubit = context.read<ThemeModeCubit>();
    final mode = await showGlassSheet<ThemeMode>(
      context,
      title: 'Appearance',
      builder: (sheetContext) => GroupedSection(
        children: [
          for (final mode in ThemeMode.values)
            GroupedRow(
              title: themeLabel(mode),
              trailing: mode == current
                  ? Icon(AppIcons.check, color: sheetContext.colors.accent)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(mode),
            ),
        ],
      ),
    );
    if (mode != null) cubit.select(mode);
  }

  Future<void> _setAppLock(
    BuildContext context, {
    required bool enabled,
  }) async {
    final result = await context.read<AppLockCubit>().setEnabled(
      enabled: enabled,
    );
    if (result == AppLockChange.done && enabled && context.mounted) {
      context.track(AnalyticsEvent.appLockEnabled);
    }
    if (result != AppLockChange.unavailable || !context.mounted) return;
    await showGlassSheet<void>(
      context,
      title: 'Set a screen lock first',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'App lock uses your phone\'s fingerprint, face or PIN. Add one '
            "in your phone's Settings, then turn app lock on.",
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
  }

  Future<void> _setReminders(
    BuildContext context, {
    required bool enabled,
  }) async {
    final ok = await context.read<RemindersCubit>().setEnabled(
      enabled: enabled,
    );
    if (ok && enabled && context.mounted) {
      context.track(AnalyticsEvent.remindersEnabled);
    }
    if (ok || !context.mounted) return;
    await showGlassSheet<void>(
      context,
      title: 'Notifications are off',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'To get bill reminders, allow notifications for this app in '
            "your phone's Settings, then turn reminders on again.",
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
  }

  Future<void> _setDailyReview(
    BuildContext context, {
    required bool enabled,
  }) async {
    final ok = await context.read<DailyReviewCubit>().setEnabled(
      enabled: enabled,
    );
    if (ok || !context.mounted) return;
    await showGlassSheet<void>(
      context,
      title: 'Notifications are off',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'To get a daily review, allow notifications for this app in '
            "your phone's Settings, then turn it on again.",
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
  }

  @override
  Widget build(BuildContext context) {
    final config = context.read<AppConfig>();
    final walletCount = context.select<LedgerCubit, int>(
      (c) => c.state.wallets.length,
    );
    final styles = context.textStyles;

    return PageScaffold(
      title: 'Profile',
      children: [
        const _ProfileCard(),
        const SizedBox(height: AppSpacing.lg),
        const _ProCard(),
        const SizedBox(height: AppSpacing.xxl),
        GroupedSection(
          header: 'Account',
          children: [
            GroupedRow(
              icon: AppIcons.cash,
              title: 'Wallets',
              subtitle: walletCount == 0
                  ? 'Cash wallet is created with your first transaction'
                  : '$walletCount ${walletCount == 1 ? 'wallet' : 'wallets'}',
              showChevron: true,
              onTap: () => context.push(AppRoutes.wallets),
            ),
            GroupedRow(
              icon: AppIcons.tag,
              title: 'Categories',
              subtitle: 'Add your own, rename or recolor them',
              showChevron: true,
              onTap: () => context.push(AppRoutes.categories),
            ),
            BlocBuilder<SocialCubit, SocialState>(
              builder: (context, social) => GroupedRow(
                icon: AppIcons.user,
                title: 'Friends',
                subtitle: social.pending > 0
                    ? '${social.pending} waiting for your answer'
                    : 'Split bills, spin the wheel, save together',
                showChevron: true,
                onTap: () => context.push(FriendsPage.route),
              ),
            ),
            GroupedRow(
              icon: AppIcons.restore,
              title: 'Import from your bank',
              subtitle: 'A statement file: CSV, OFX, QFX or QIF',
              showChevron: true,
              onTap: () => context.push(ImportPage.route),
            ),
            if (context.select<AutoTrackCubit, bool>((c) => c.state.supported))
              BlocBuilder<AutoTrackCubit, AutoTrackState>(
                builder: (context, state) => GroupedRow(
                  icon: AppIcons.sync,
                  title: 'Automatic tracking',
                  subtitle: state.active
                      ? '${state.links.length} bank '
                            '${state.links.length == 1 ? 'app' : 'apps'} linked'
                      : 'Record payments from your bank app on their own',
                  showChevron: true,
                  onTap: () => context.push(AppRoutes.autoTrack),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        GroupedSection(
          header: 'Preferences',
          children: [
            BlocBuilder<CurrencyCubit, CurrencyState>(
              builder: (context, state) => GroupedRow(
                icon: AppIcons.currency,
                title: 'Currency',
                subtitle: currencySubtitle(state),
                trailing: Text(
                  state.currency.code,
                  style: styles.callout.copyWith(
                    color: context.colors.labelSecondary,
                  ),
                ),
                showChevron: true,
                onTap: () => context.push(AppRoutes.currency),
              ),
            ),
            BlocBuilder<HomeWalletCubit, String?>(
              builder: (context, id) {
                final wallet = context
                    .select<LedgerCubit, LedgerState>((c) => c.state)
                    .wallets
                    .where((w) => w.id == id)
                    .firstOrNull;
                return GroupedRow(
                  icon: AppIcons.home,
                  title: 'Balance on Home',
                  subtitle: wallet == null
                      ? 'All wallets, your total'
                      : '${wallet.name} first',
                  showChevron: true,
                  onTap: () => pickHomeWallet(context),
                );
              },
            ),
            BlocBuilder<ThemeModeCubit, ThemeMode>(
              builder: (context, mode) => GroupedRow(
                icon: AppIcons.appearance,
                title: 'Appearance',
                subtitle: themeLabel(mode),
                showChevron: true,
                onTap: () => _pickTheme(context, mode),
              ),
            ),
            BlocBuilder<RemindersCubit, bool>(
              builder: (context, enabled) => GroupedRow(
                icon: AppIcons.reminder,
                title: 'Bill reminders',
                subtitle: 'The evening before and the morning a bill is due',
                trailing: Switch.adaptive(
                  value: enabled,
                  onChanged: (value) => _setReminders(context, enabled: value),
                ),
              ),
            ),
            BlocBuilder<DailyReviewCubit, bool>(
              builder: (context, enabled) => GroupedRow(
                icon: AppIcons.calendar,
                title: 'Daily review',
                subtitle:
                    'An evening summary on days you spend or receive money',
                trailing: Switch.adaptive(
                  value: enabled,
                  onChanged: (on) => _setDailyReview(context, enabled: on),
                ),
              ),
            ),
            BlocBuilder<AppLockCubit, AppLockState>(
              builder: (context, lock) => GroupedRow(
                icon: AppIcons.lock,
                title: 'App lock',
                subtitle: 'Fingerprint, face or phone PIN to open the app',
                trailing: Switch.adaptive(
                  value: lock.enabled,
                  onChanged: (value) => _setAppLock(context, enabled: value),
                ),
              ),
            ),
            BlocBuilder<PrivacyModeCubit, bool>(
              builder: (context, hidden) => GroupedRow(
                icon: hidden ? AppIcons.hideAmounts : AppIcons.showAmounts,
                title: 'Hide amounts',
                subtitle: 'Mask balances when using the app in public',
                trailing: Switch.adaptive(
                  value: hidden,
                  onChanged: (value) =>
                      context.read<PrivacyModeCubit>().set(hidden: value),
                ),
              ),
            ),
            // Consent can be withdrawn as easily as it was given (GDPR).
            BlocBuilder<AnalyticsConsentCubit, bool?>(
              builder: (context, accepted) => GroupedRow(
                icon: AppIcons.report,
                title: 'Usage analytics',
                subtitle:
                    'Anonymous app usage that helps us improve Tilly. '
                    'Never your amounts or transactions.',
                trailing: Switch.adaptive(
                  value: accepted ?? false,
                  onChanged: (value) => context
                      .read<AnalyticsConsentCubit>()
                      .answer(accepted: value),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        const CloudSyncSection(),
        const SizedBox(height: AppSpacing.xxl),
        GroupedSection(
          header: 'Data',
          children: [
            GroupedRow(
              icon: AppIcons.backup,
              title: 'Back up',
              subtitle: 'Everything but receipt photos, in one file',
              showChevron: true,
              onTap: () => backUp(context),
            ),
            GroupedRow(
              icon: AppIcons.restore,
              title: 'Restore from backup',
              subtitle: 'Replace what is on this phone with a backup',
              showChevron: true,
              onTap: () => restoreBackup(context),
            ),
            GroupedRow(
              icon: AppIcons.export,
              title: 'Export data',
              subtitle: 'Your transactions as a CSV spreadsheet',
              showChevron: true,
              onTap: () => showExportSheet(context),
            ),
          ],
        ),
        if (!config.isProduction) ...[
          const SizedBox(height: AppSpacing.xxl),
          GroupedSection(
            header: 'Developer',
            children: [
              GroupedRow(
                icon: AppIcons.gallery,
                title: 'Component gallery',
                subtitle: 'Motion, loading states and celebration',
                showChevron: true,
                onTap: () => context.push(AppRoutes.componentGallery),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        GroupedSection(
          header: 'About',
          children: [
            GroupedRow(
              icon: AppIcons.star,
              title: 'Rate ${Brand.appName}',
              subtitle: 'Tell others what you think on Google Play',
              showChevron: true,
              onTap: () => showRateSheet(context),
            ),
            const GroupedRow(
              icon: AppIcons.info,
              title: 'Version',
              trailing: Text('1.0.0'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xxl),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.accent.withValues(alpha: 0.7), colors.accent],
              ),
              border: Border.all(color: colors.glassHighlight, width: 3),
            ),
            child: Icon(AppIcons.user, size: 30, color: colors.onAccent),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Free plan', style: styles.title3),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Everything stays private on this device.',
                  style: styles.footnote,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What Pro adds. Purchases arrive with the payments phase.
class _ProCard extends StatelessWidget {
  const _ProCard();

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    final styles = context.textStyles;
    final isPro = context.select<ProCubit, bool>((c) => c.state.isPro);
    return PressableScale(
      onPressed: () => context.push(AppRoutes.pro),
      semanticLabel: isPro ? 'Pro, active' : 'Get Pro',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.xxl),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF14B8A6), Color(0xFF0B6E61)],
          ),
          border: Border.all(color: const Color(0x40FFFFFF)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x400B6E61),
              blurRadius: 24,
              spreadRadius: -6,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(AppIcons.pro, color: white, size: 22),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Pro',
                    style: styles.title3.copyWith(color: white),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    isPro ? 'Active' : 'Get Pro',
                    style: styles.caption.copyWith(color: white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Back up and sync your money securely across devices.',
              style: styles.callout.copyWith(color: white),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isPro
                  ? 'Thank you for supporting the app.'
                  : r'$4.99 a month or $49.99 a year',
              style: styles.footnote.copyWith(
                color: white.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
