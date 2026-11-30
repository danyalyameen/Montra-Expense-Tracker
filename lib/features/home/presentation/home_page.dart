import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/components/skeleton.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/engagement/presentation/pro_tip_card.dart';
import 'package:expense_tracker/features/home/domain/safe_to_spend.dart';
import 'package:expense_tracker/features/home/presentation/home_wallet_cubit.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:expense_tracker/features/planning/presentation/planning_ui.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// The dashboard, in the original app's order: who you are, the account
/// balance, this month's income and expense, then recent transactions.
class HomePage extends StatefulWidget {
  const HomePage({this.now, super.key});

  /// Injectable clock for tests and screenshots.
  final DateTime? now;

  static const int recentCount = 5;

  static String greeting(DateTime now) => switch (now.hour) {
    < 12 => 'Good morning',
    < 17 => 'Good afternoon',
    _ => 'Good evening',
  };

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// The wallet shown in the balance; null for all of them. Starts at the
  /// one chosen for Home (Profile → Balance on Home).
  late String? _walletId = context.read<HomeWalletCubit>().state;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (cubit) => cubit.state.currency,
    );
    final today = widget.now ?? DateTime.now();
    final recent = ledger.transactions.take(HomePage.recentCount).toList();
    final wallet = ledger.wallets.where((w) => w.id == _walletId).firstOrNull;

    return BlocListener<HomeWalletCubit, String?>(
      listener: (context, id) => setState(() => _walletId = id),
      child: PageScaffold(
        header: _Header(greeting: HomePage.greeting(today)),
        children: [
          const SizedBox(height: AppSpacing.sm),
          _BalancePager(
            ledger: ledger,
            currency: currency,
            walletId: wallet?.id,
            onWallet: (id) => setState(() => _walletId = id),
            onChooseDefault: () => unawaited(pickHomeWallet(context)),
          ),
          const SizedBox(height: AppSpacing.xxl),
          const _FriendsBanner(),
          const _ReviewBanner(),
          const ProTipCard(),
          _IncomeExpenseCards(
            totals: wallet == null
                ? ledger.totalsForMonth(today, currency)
                : ledger.totalsForMonth(
                    today,
                    wallet.openingBalance.currency,
                    walletId: wallet.id,
                  ),
          ),
          _SafeToSpendCard(
            safe: ledger.ready
                ? SafeToSpend.compute(ledger, today, currency)
                : null,
          ),
          _UpcomingPayments(ledger: ledger, now: today),
          const SizedBox(height: AppSpacing.xxxl),
          SectionHeader(
            title: 'Recent transactions',
            actionLabel: recent.isEmpty ? null : 'See all',
            onAction: () => context.go(AppRoutes.transactions),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!ledger.ready)
            const GlassList(
              children: [
                Skeleton(child: SkeletonListTile()),
                Skeleton(child: SkeletonListTile()),
                Skeleton(child: SkeletonListTile()),
              ],
            )
          else if (recent.isEmpty)
            EmptyState(
              icon: AppIcons.transactions,
              title: 'No transactions yet',
              message:
                  'Bring in your past transactions from your bank to see where '
                  'your money goes, or tap + to add one.',
              action: AppButton(
                label: 'Import transactions',
                icon: AppIcons.restore,
                onPressed: () => context.push(ImportPage.route),
              ),
            )
          else
            GlassList(
              children: [
                for (final t in recent)
                  TransactionRow(
                    key: ValueKey(t.id),
                    transaction: t,
                    ledger: ledger,
                    onTap: () =>
                        context.push(AppRoutes.transactionDetails(t.id)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.greeting});

  final String greeting;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final hidden = context.select<PrivacyModeCubit, bool>((c) => c.state);
    return Row(
      children: [
        PressableScale(
          onPressed: () => context.go(AppRoutes.profile),
          semanticLabel: 'Profile',
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.accent.withValues(alpha: 0.75), colors.accent],
              ),
              border: Border.all(color: colors.glassHighlight, width: 2),
            ),
            child: Icon(AppIcons.user, size: 22, color: colors.onAccent),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: styles.footnote),
              Semantics(
                header: true,
                child: Text('Dashboard', style: styles.title2),
              ),
            ],
          ),
        ),
        GlassIconButton(
          icon: hidden ? AppIcons.hideAmounts : AppIcons.showAmounts,
          semanticLabel: hidden ? 'Show amounts' : 'Hide amounts',
          color: colors.labelSecondary,
          onPressed: () => context.read<PrivacyModeCubit>().toggle(),
        ),
      ],
    );
  }
}

/// The balance of all wallets together, or swipe for each wallet on its
/// own (in its own currency). The cards below follow the chosen wallet.
class _BalancePager extends StatefulWidget {
  const _BalancePager({
    required this.ledger,
    required this.currency,
    required this.walletId,
    required this.onWallet,
    required this.onChooseDefault,
  });

  final LedgerState ledger;
  final Currency currency;
  final String? walletId;
  final ValueChanged<String?> onWallet;

  /// Long press: choose which balance Home opens with.
  final VoidCallback onChooseDefault;

  @override
  State<_BalancePager> createState() => _BalancePagerState();
}

class _BalancePagerState extends State<_BalancePager> {
  late final PageController _pages = PageController(
    initialPage: _indexOf(widget.walletId),
  );

  int _indexOf(String? walletId) {
    final i = widget.ledger.wallets.indexWhere((w) => w.id == walletId);
    return i < 0 ? 0 : i + 1;
  }

  @override
  void didUpdateWidget(_BalancePager old) {
    super.didUpdateWidget(old);
    // A new choice for Home, or the shown wallet was deleted.
    // After this frame: moving the pages reports back to Home, which must
    // not rebuild while it is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pages.hasClients) return;
      final want = _indexOf(widget.walletId);
      if ((_pages.page ?? 0).round() != want) _pages.jumpToPage(want);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) => unawaited(
    _pages.animateToPage(
      page,
      duration: Motion.of(context, const Duration(milliseconds: 320)),
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final ledger = widget.ledger;
    final wallets = ledger.wallets;
    final scaler = MediaQuery.textScalerOf(context);
    final height = scaler.scale(22) + AppSpacing.xs + scaler.scale(52) + 4;

    if (!ledger.ready) {
      return Column(
        children: [
          Text('Account balance', style: styles.subheadline),
          const SizedBox(height: AppSpacing.xs),
          const Skeleton(child: SkeletonBox(width: 180, height: 46)),
        ],
      );
    }

    Widget page(String label, IconData? icon, Money amount) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: colors.labelSecondary),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: styles.subheadline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(
              amount,
              style: styles.amountLarge.copyWith(fontSize: 44, height: 1.15),
            ),
          ),
        ),
      ],
    );

    final total = page(
      wallets.length > 1 ? 'All wallets' : 'Account balance',
      null,
      ledger.balance(widget.currency),
    );
    // One wallet (or none): nothing to swipe through.
    if (wallets.length < 2) return SizedBox(height: height, child: total);

    final current = _indexOf(widget.walletId);
    return GestureDetector(
      onLongPress: () {
        unawaited(AppHaptics.soft());
        widget.onChooseDefault();
      },
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: PageView(
              controller: _pages,
              onPageChanged: (i) {
                unawaited(AppHaptics.tap());
                widget.onWallet(i == 0 ? null : wallets[i - 1].id);
              },
              children: [
                total,
                for (final w in wallets)
                  page(w.name, w.type.icon, ledger.walletBalance(w)),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Dots, also tappable, so the other wallets are easy to find.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i <= wallets.length; i++)
                Semantics(
                  button: true,
                  selected: i == current,
                  label: i == 0
                      ? 'Balance of all wallets'
                      : 'Balance of ${wallets[i - 1].name}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _go(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: AppSpacing.sm,
                      ),
                      child: AnimatedContainer(
                        duration: Motion.of(context),
                        curve: Curves.easeOutCubic,
                        width: i == current ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == current
                              ? colors.accent
                              : colors.labelTertiary.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Which balance Home opens with: all wallets, or one wallet.
Future<void> pickHomeWallet(BuildContext context) async {
  final cubit = context.read<HomeWalletCubit>();
  final wallets = context.read<LedgerCubit>().state.wallets;
  final current = wallets.any((w) => w.id == cubit.state) ? cubit.state : null;
  final picked = await showGlassSheet<(String?,)>(
    context,
    title: 'Balance on Home',
    builder: (sheetContext) {
      Widget? check(String? id) => id == current
          ? Icon(AppIcons.check, color: sheetContext.colors.accent)
          : null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Home opens with this balance. You can still swipe to the others.',
            textAlign: TextAlign.center,
            style: sheetContext.textStyles.footnote,
          ),
          const SizedBox(height: AppSpacing.md),
          GroupedSection(
            children: [
              GroupedRow(
                icon: AppIcons.wallet,
                title: 'All wallets',
                subtitle: 'Your total balance',
                trailing: check(null),
                onTap: () => Navigator.of(sheetContext).pop((null,)),
              ),
              for (final w in wallets)
                GroupedRow(
                  icon: w.type.icon,
                  title: w.name,
                  trailing: check(w.id),
                  onTap: () => Navigator.of(sheetContext).pop((w.id,)),
                ),
            ],
          ),
        ],
      );
    },
  );
  if (picked != null) cubit.select(picked.$1);
}

class _IncomeExpenseCards extends StatelessWidget {
  const _IncomeExpenseCards({required this.totals});

  final PeriodTotals totals;

  @override
  Widget build(BuildContext context) {
    // Tapping either card opens this month's financial report.
    void openReport() => context.push(AppRoutes.report(DateTime.now()));
    return Row(
      children: [
        Expanded(
          child: PressableScale(
            onPressed: openReport,
            haptic: false,
            child: _TotalCard(
              type: TransactionType.income,
              amount: totals.income,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: PressableScale(
            onPressed: openReport,
            haptic: false,
            child: _TotalCard(
              type: TransactionType.expense,
              amount: totals.expense,
            ),
          ),
        ),
      ],
    );
  }
}

/// "Safe to spend today": what is left per day this month once bills and
/// goal savings are covered. Hidden until there is income to plan with.
class _SafeToSpendCard extends StatelessWidget {
  const _SafeToSpendCard({required this.safe});

  final SafeToSpend? safe;

  @override
  Widget build(BuildContext context) {
    final safe = this.safe;
    if (safe == null) return const SizedBox.shrink();
    final colors = context.colors;
    final styles = context.textStyles;
    final days = safe.daysLeft == 1
        ? 'last day'
        : '${safe.daysLeft} days to go';
    final committed = [
      if (safe.bills.isPositive) 'bills',
      if (safe.goals.isPositive) 'goals',
    ].join(' and ');
    final after = committed.isEmpty ? '' : ' after $committed';

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: PressableScale(
        onPressed: () => context.push(AppRoutes.report(DateTime.now())),
        haptic: false,
        semanticLabel: safe.isOver
            ? 'Over plan by ${(-safe.leftThisMonth).format()} this month'
            : 'Safe to spend today, ${safe.perDay.format()}',
        child: GlassSurface(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              CategoryTile(
                icon: safe.isOver ? AppIcons.priceUp : AppIcons.savings,
                color: safe.isOver ? colors.expense : colors.income,
                size: 44,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      safe.isOver
                          ? 'Over plan this month'
                          : 'Safe to spend today',
                      style: styles.footnote,
                    ),
                    AmountText(
                      safe.isOver ? -safe.leftThisMonth : safe.perDay,
                      style: styles.title2.copyWith(
                        fontFeatures: styles.amount.fontFeatures,
                        color: safe.isOver ? colors.expense : colors.label,
                      ),
                    ),
                    Text(
                      safe.isOver
                          ? 'Your bills and goals need more than is left'
                          : '${safe.leftThisMonth.format()} left$after, $days',
                      style: styles.caption,
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.forward, size: 18, color: colors.labelTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Solid colored card like the original app's, with a glass icon chip.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.type, required this.amount});

  final TransactionType type;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    final styles = context.textStyles;
    final gradient = type.headerGradient;
    return Semantics(
      container: true,
      label: '${type.label} this month',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.xxl),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          border: Border.all(color: const Color(0x40FFFFFF)),
          boxShadow: [
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.35),
              blurRadius: 24,
              spreadRadius: -6,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0x33FFFFFF),
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(color: const Color(0x4DFFFFFF)),
              ),
              child: Icon(type.icon, color: white, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      type.label,
                      style: styles.footnote.copyWith(
                        color: white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AmountText(
                      amount,
                      style: styles.amount.copyWith(color: white, fontSize: 18),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bills and income due in the next week, so nothing comes as a surprise.
/// Hidden when nothing is coming up.
class _UpcomingPayments extends StatelessWidget {
  const _UpcomingPayments({required this.ledger, required this.now});

  final LedgerState ledger;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final soon = [
      ...ledger.recurringDue(now),
      ...ledger.recurringUpcoming(now, days: 7),
    ];
    if (soon.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Upcoming payments',
            actionLabel: 'See all',
            onAction: () =>
                context.go(AppRoutes.planSection(PlanningSection.recurring)),
          ),
          const SizedBox(height: AppSpacing.md),
          GlassList(
            children: [
              for (final rule in soon.take(3))
                Padding(
                  key: ValueKey(rule.id),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      if (ledger.categoryById(rule.categoryId) case final c?)
                        CategoryTile.forCategory(c)
                      else
                        CategoryTile(
                          icon: rule.type.icon,
                          color: rule.type.color(colors),
                        ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rule.name,
                              style: context.textStyles.callout.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dueLabel(rule.nextDue, now),
                              style: context.textStyles.footnote,
                            ),
                          ],
                        ),
                      ),
                      AmountText(
                        rule.type == TransactionType.expense
                            ? -rule.amount
                            : rule.amount,
                        colorBySign: true,
                        showPlusSign: true,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "3 payments need a category": payments Tilly recorded from a linked bank
/// app on its own. Hidden when there is nothing to review.
class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner();

  @override
  Widget build(BuildContext context) {
    final (needs, filled) = context.select<AutoTrackCubit, (int, int)>(
      (c) => (c.state.review.length, c.state.filled.length),
    );
    if (needs == 0 && filled == 0) return const SizedBox.shrink();
    final message = needs > 0
        ? (needs == 1
              ? '1 new payment from your bank needs a category'
              : '$needs new payments from your bank need a category')
        : (filled == 1
              ? 'Tilly filled in 1 payment for you. Check it'
              : 'Tilly filled in $filled payments for you. Check them');
    final colors = context.colors;
    final styles = context.textStyles;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: PressableScale(
        onPressed: () => context.push(AutoTrackPage.reviewRoute),
        child: GlassSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Icon(AppIcons.sync, color: colors.accent, size: 22),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  message,
                  style: styles.callout.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Icon(AppIcons.chevronRight, color: colors.labelSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// "2 friends are waiting for your answer": bills, the wheel, requests.
class _FriendsBanner extends StatelessWidget {
  const _FriendsBanner();

  @override
  Widget build(BuildContext context) {
    final pending = context.select<SocialCubit, int>((c) => c.state.pending);
    if (pending == 0) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: PressableScale(
        onPressed: () => context.push(FriendsPage.route),
        child: GlassSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Icon(AppIcons.user, color: colors.accent, size: 22),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  pending == 1
                      ? 'A friend is waiting for your answer'
                      : '$pending things from friends need your answer',
                  style: context.textStyles.callout.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(AppIcons.chevronRight, color: colors.labelSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
