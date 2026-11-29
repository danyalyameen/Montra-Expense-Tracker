import 'dart:async';
import 'dart:typed_data';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/presentation/ai_categories_row.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:expense_tracker/features/profile/presentation/wallets_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Profile → Automatic tracking: notification access, which bank app
/// feeds which wallet, bank balance checks and the review list.
class AutoTrackPage extends StatefulWidget {
  const AutoTrackPage({super.key});

  static const String reviewRoute = '/autotrack/review';

  @override
  State<AutoTrackPage> createState() => _AutoTrackPageState();
}

class _AutoTrackPageState extends State<AutoTrackPage>
    with WidgetsBindingObserver {
  /// Names and icons of the phone's apps, for the linked list.
  Map<String, InstalledApp> _apps = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadApps());
  }

  Future<void> _loadApps() async {
    final apps = await context.read<AutoTrackCubit>().installedApps();
    if (!mounted) return;
    setState(() => _apps = {for (final a in apps) a.packageName: a});
  }

  // Coming back from the system's notification access screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<AutoTrackCubit>().refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _linkApp() async {
    final cubit = context.read<AutoTrackCubit>();
    final ledgerCubit = context.read<LedgerCubit>();
    if (!await ensurePro(
          context,
          withinFree: cubit.state.links.length < FreeLimits.autoTrackApps,
          source: 'autotrack',
        ) ||
        !mounted) {
      return;
    }
    final app = await showGlassSheet<InstalledApp>(
      context,
      title: 'Choose your bank app',
      builder: (_) => _AppPicker(apps: _apps.values.toList()),
    );
    if (app == null || !mounted) return;
    if (ledgerCubit.state.wallets.isEmpty) {
      await showAddWalletSheet(context);
      if (!mounted || ledgerCubit.state.wallets.isEmpty) return;
    }
    final walletId = await showWalletPicker(
      context,
      ledger: ledgerCubit.state,
      selectedId: cubit.state.links[app.packageName],
      title: '${app.name} updates which wallet?',
    );
    if (walletId == null || !mounted) return;
    await cubit.link(app.packageName, walletId);
    if (mounted) AppToast.show(context, '${app.name} linked');
  }

  Future<void> _editLink(String packageName, String name) async {
    final cubit = context.read<AutoTrackCubit>();
    final ledger = context.read<LedgerCubit>().state;
    final action = await showGlassSheet<String>(
      context,
      title: name,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.cash,
            title: 'Change wallet',
            onTap: () => Navigator.of(sheetContext).pop('wallet'),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Stop tracking this app',
            onTap: () => Navigator.of(sheetContext).pop('unlink'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'unlink') {
      await cubit.unlink(packageName);
    } else if (action == 'wallet') {
      final walletId = await showWalletPicker(
        context,
        ledger: ledger,
        selectedId: cubit.state.links[packageName],
      );
      if (walletId != null) await cubit.link(packageName, walletId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AutoTrackCubit>().state;
    final ledger = context.watch<LedgerCubit>().state;
    final cubit = context.read<AutoTrackCubit>();
    final styles = context.textStyles;
    final colors = context.colors;
    final checks = cubit.balanceChecks().where((c) => !c.matches).toList();

    return DetailScaffold(
      title: 'Automatic tracking',
      bottom: state.hasAccess
          ? AppButton(
              label: 'Link a bank app',
              icon: AppIcons.add,
              expanded: true,
              onPressed: _linkApp,
            )
          : AppButton(
              label: 'Allow notification access',
              icon: AppIcons.privacy,
              expanded: true,
              onPressed: cubit.openAccessSettings,
            ),
      children: [
        Text(
          'When your bank app tells you about a payment, Tilly records it '
          'in the right wallet, so your balance always matches your bank.',
          style: styles.subheadline,
        ),
        const SizedBox(height: AppSpacing.xl),
        if (!state.hasAccess) const _Disclosure(),
        if (state.review.isNotEmpty) ...[
          GroupedSection(
            children: [
              GroupedRow(
                icon: AppIcons.tag,
                title: 'Review payments',
                subtitle:
                    '${state.review.length} waiting for a category or note',
                showChevron: true,
                onTap: () => context.push(AutoTrackPage.reviewRoute),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        if (checks.isNotEmpty) ...[
          GroupedSection(
            header: 'Balance check',
            children: [
              for (final c in checks)
                GroupedRow(
                  icon: AppIcons.bank,
                  title:
                      ledger.wallets
                          .where((w) => w.id == c.walletId)
                          .firstOrNull
                          ?.name ??
                      'Wallet',
                  subtitle:
                      'Bank says ${c.reported.format()}, '
                      'Tilly says ${c.computed.format()}',
                  trailing: AppButton(
                    label: 'Match',
                    compact: true,
                    variant: AppButtonVariant.tonal,
                    onPressed: () async {
                      await cubit.matchBankBalance(c);
                      if (context.mounted) {
                        AppToast.show(context, 'Balance matched to bank');
                      }
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        if (state.aiAvailable) ...[
          const AiCategoriesRow(),
          const SizedBox(height: AppSpacing.xxl),
        ],
        if (state.hasAccess) ...[
          const _Tips(),
          const SizedBox(height: AppSpacing.xxl),
        ],
        if (state.links.isNotEmpty)
          GroupedSection(
            header: 'Linked apps',
            children: [
              for (final e in state.links.entries)
                GroupedRow(
                  leading: _AppIcon(_apps[e.key]?.icon),
                  title: _apps[e.key]?.name ?? e.key,
                  subtitle:
                      '→ ${ledger.wallets.where((w) => w.id == e.value).firstOrNull?.name ?? 'Missing wallet'}',
                  showChevron: true,
                  onTap: () => _editLink(e.key, _apps[e.key]?.name ?? e.key),
                ),
            ],
          )
        else if (state.hasAccess)
          Text(
            'Link the app of each bank or card you use, and choose the '
            'wallet it updates.',
            style: styles.footnote.copyWith(color: colors.labelSecondary),
          ),
      ],
    );
  }
}

/// Shown before sending the user to Android's notification access screen,
/// as Google Play requires: what is read, what is not, and where it goes.
class _Disclosure extends StatelessWidget {
  const _Disclosure();

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.accent),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: styles.callout)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: GlassSurface(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How it works',
              style: styles.headline.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.md),
            point(
              AppIcons.privacy,
              'Tilly needs notification access. Android will ask you to '
              'allow it on the next screen.',
            ),
            point(
              AppIcons.bank,
              'Only notifications from the bank apps you link are read. '
              'Messages, chats and every other app are ignored.',
            ),
            point(
              AppIcons.lock,
              'The amount, payee and balance are read on your phone and '
              'never leave it. You can turn this off at any time.',
            ),
          ],
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon(this.bytes);

  final List<int>? bytes;

  @override
  Widget build(BuildContext context) {
    final b = bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 36,
        height: 36,
        child: b == null
            ? ColoredBox(
                color: context.colors.accent.withValues(alpha: 0.14),
                child: Icon(
                  AppIcons.bank,
                  size: 20,
                  color: context.colors.accent,
                ),
              )
            : Image.memory(
                Uint8List.fromList(b),
                gaplessPlayback: true,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}

class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.apps});

  final List<InstalledApp> apps;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final apps = widget.apps
        .where((a) => q.isEmpty || a.name.toLowerCase().contains(q))
        .toList();
    final finance = apps.where((a) => a.looksFinancial).toList();
    final others = apps.where((a) => !a.looksFinancial).toList();
    GroupedRow row(InstalledApp a) => GroupedRow(
      leading: _AppIcon(a.icon),
      title: a.name,
      onTap: () => Navigator.of(context).pop(a),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          hint: 'Search apps',
          textCapitalization: TextCapitalization.none,
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: AppSpacing.md),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (widget.apps.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      'Loading your apps…',
                      style: context.textStyles.subheadline,
                    ),
                  ),
                if (finance.isNotEmpty)
                  GroupedSection(
                    header: 'Banks and payments',
                    children: [for (final a in finance) row(a)],
                  ),
                if (finance.isNotEmpty && others.isNotEmpty)
                  const SizedBox(height: AppSpacing.lg),
                if (others.isNotEmpty)
                  GroupedSection(
                    header: 'Other apps',
                    children: [for (final a in others) row(a)],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What makes tracking reliable, in the bank app and on the phone.
class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    Widget tip(String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(AppIcons.info, size: 16, color: colors.labelSecondary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: styles.footnote.copyWith(color: colors.labelSecondary),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tip(
          'In your bank app, turn on notifications for every payment, '
          'incoming money and direct debit, with the amount shown.',
        ),
        tip(
          'If the bank app is locked by your phone or kept in Private '
          'space, its notifications reach Tilly only after you unlock it, '
          'and get the time of the unlock. Check the date in Review.',
        ),
        tip(
          'Banks that do not notify for subscriptions or salary: add them '
          'under Plan → Recurring and Tilly records them on the day.',
        ),
      ],
    );
  }
}
