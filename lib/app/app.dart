import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/brand/tilly_logo.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/theme/material_theme.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_consent_cubit.dart';
import 'package:expense_tracker/core/observability/analytics_consent_gate.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/core/security/app_lock_cubit.dart';
import 'package:expense_tracker/core/security/app_lock_gate.dart';
import 'package:expense_tracker/core/security/device_auth.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/core/sharing/file_sharer.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_store.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_runner.dart';
import 'package:expense_tracker/features/engagement/data/engagement_store.dart';
import 'package:expense_tracker/features/engagement/data/store_review.dart';
import 'package:expense_tracker/features/engagement/presentation/engagement.dart';
import 'package:expense_tracker/features/home/presentation/home_wallet_cubit.dart';
import 'package:expense_tracker/features/import/data/pdfrx_text_reader.dart';
import 'package:expense_tracker/features/import/data/shared_files.dart';
import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/recurring_autopost.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/push/presentation/push_runner.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/reminders/presentation/daily_review_cubit.dart';
import 'package:expense_tracker/features/reminders/presentation/reminders_cubit.dart';
import 'package:expense_tracker/features/scan/presentation/qr_scanner.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:expense_tracker/features/social/data/avatar_cache.dart';
import 'package:expense_tracker/features/social/data/invite_links.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/invite_runner.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:expense_tracker/features/sync/presentation/sync_cubit.dart';
import 'package:expense_tracker/features/transactions/data/pdfrx_page_renderer.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:expense_tracker/features/transactions/domain/pdf_receipt.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_actions/quick_actions.dart';

class App extends StatefulWidget {
  const App({
    required this.config,
    required this.regionDetector,
    required this.ledgerRepository,
    required this.settings,
    required this.reminderScheduler,
    this.initialLocation = AppRoutes.home,
    this.fileSharer = const SharePlusFileSharer(),
    this.deviceAuth = const LocalDeviceAuth(),
    this.receipts = const DeviceReceiptStore(),
    this.analytics = const NoAnalytics(),
    this.subscriptions = const UnavailableSubscriptions(),
    this.cloud = const CloudServices.none(),
    this.showLogoIntro = false,
    this.avatarCache,
    this.push = const NoPush(),
    this.autoTrack = const UnsupportedAutoTrack(),
    this.pdfText = const PdfrxTextReader(),
    this.sharedFiles = const NoSharedFiles(),
    this.pdfPages = const PdfrxPageRenderer(),
    this.storeReview = const NoStoreReview(),
    this.inviteLinks = const NoInviteLinks(),
    this.qrScanner = const CameraQrScanner(),
    super.key,
  });

  final AppConfig config;
  final RegionDetector regionDetector;
  final LedgerRepository ledgerRepository;
  final SettingsStore settings;
  final ReminderScheduler reminderScheduler;
  final String initialLocation;
  final FileSharer fileSharer;
  final DeviceAuth deviceAuth;
  final ReceiptStore receipts;
  final Analytics analytics;
  final Subscriptions subscriptions;
  final CloudServices cloud;

  /// Reads linked bank apps' payment notifications (Android).
  final AutoTrackPlatform autoTrack;

  /// Reads PDF statements for import.
  final PdfTextReader pdfText;

  /// Statement files shared with Tilly from other apps.
  final SharedFiles sharedFiles;

  /// Turns PDF receipts into images.
  final PdfPageRenderer pdfPages;

  /// Google Play's review dialog and store page.
  final StoreReview storeReview;

  /// Friend invite links and Play install referrers.
  final InviteLinks inviteLinks;

  /// Reads QR codes with the camera.
  final QrScanner qrScanner;

  /// The logo animation on a cold start (off in tests).
  final bool showLogoIntro;

  /// Friends' pictures on the phone; null uses the app's folder.
  final AvatarCache? avatarCache;

  /// Friends' push notifications; none without Firebase.
  final PushService push;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final GoRouter _router = createRouter(
    initialLocation: widget.initialLocation,
  );
  late final StreamSubscription<String> _reminderTaps;

  @override
  void initState() {
    super.initState();
    // A tapped bill reminder opens the list of upcoming payments.
    _reminderTaps = widget.reminderScheduler.taps.listen((payload) {
      if (payload == dailyReviewPayload) {
        // Today's payments: those Tilly recorded first, else the list.
        _router.go(AppRoutes.transactions);
        if (_hasAutoTrackReview) {
          unawaited(_router.push(AutoTrackPage.reviewRoute));
        }
      } else {
        _router.go(AppRoutes.planSection(PlanningSection.recurring));
      }
    });
    unawaited(_setUpShortcuts());
    // A statement shared with Tilly (an email attachment) opens Import.
    unawaited(_openSharedFile());
    _sharedFiles = widget.sharedFiles.incoming.listen(
      (_) => unawaited(_openSharedFile()),
    );
    unawaited(widget.analytics.track(AnalyticsEvent.appOpened));
    // Screen views by route pattern ("/transaction/:id"), never with ids.
    _router.routerDelegate.addListener(_trackScreen);
  }

  String? _lastScreen;
  late final StreamSubscription<void> _sharedFiles;

  Future<void> _openSharedFile() async {
    final file = await widget.sharedFiles.take();
    if (file == null || !mounted) return;
    unawaited(_router.push(ImportPage.route, extra: file));
  }

  /// Set by the auto-track provider once it exists.
  bool Function() _autoTrackHasItems = () => false;
  bool get _hasAutoTrackReview => _autoTrackHasItems();

  void _trackScreen() {
    // The top-most route, pushed ones included.
    final path = _router.state.fullPath ?? '';
    if (path.isEmpty || path == _lastScreen) return;
    _lastScreen = path;
    unawaited(widget.analytics.screen(path));
  }

  /// Long-pressing the app icon offers Add expense, Add income and
  /// Transfer, straight to the form.
  Future<void> _setUpShortcuts() async {
    const shortcuts = QuickActions();
    try {
      await shortcuts.initialize((action) {
        final type = TransactionType.values.asNameMap()[action];
        if (type != null) {
          unawaited(_router.push(AppRoutes.addTransaction(type)));
        }
      });
      await shortcuts.setShortcutItems(const [
        ShortcutItem(type: 'expense', localizedTitle: 'Add expense'),
        ShortcutItem(type: 'income', localizedTitle: 'Add income'),
        ShortcutItem(type: 'transfer', localizedTitle: 'Transfer'),
      ]);
    } on MissingPluginException {
      // Tests, and platforms without app shortcuts.
    }
  }

  @override
  void dispose() {
    unawaited(_reminderTaps.cancel());
    unawaited(_sharedFiles.cancel());
    _router.routerDelegate.removeListener(_trackScreen);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: widget.config),
        RepositoryProvider.value(value: widget.fileSharer),
        RepositoryProvider.value(value: widget.settings),
        RepositoryProvider.value(value: widget.receipts),
        RepositoryProvider.value(value: widget.analytics),
        RepositoryProvider<PdfTextReader>.value(value: widget.pdfText),
        RepositoryProvider<PdfPageRenderer>.value(value: widget.pdfPages),
        RepositoryProvider<QrScanner>.value(value: widget.qrScanner),
        RepositoryProvider(
          create: (_) => Engagement(
            store: EngagementStore(widget.settings),
            review: widget.storeReview,
          ),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeModeCubit(widget.settings)),
          BlocProvider(create: (_) => PrivacyModeCubit(widget.settings)),
          BlocProvider(create: (_) => HomeWalletCubit(widget.settings)),
          BlocProvider(create: (_) => LedgerCubit(widget.ledgerRepository)),
          BlocProvider(
            create: (_) => ProCubit(
              subscriptions: widget.subscriptions,
              analytics: widget.analytics,
              accountId: () => widget.cloud.auth.currentUser?.id,
            ),
          ),
          BlocProvider(
            lazy: false, // syncs from launch
            create: (context) {
              final pro = context.read<ProCubit>();
              return SyncCubit(
                auth: widget.cloud.auth,
                engine: widget.cloud.engine,
                cloud: widget.cloud.store,
                receipts: widget.cloud.receipts,
                subscriptions: widget.subscriptions,
                settings: widget.settings,
                analytics: widget.analytics,
                proChanges: pro.stream.map((s) => s.isPro).distinct(),
                isPro: pro.state.isPro,
                localWrites: widget.cloud.localWrites,
              );
            },
          ),
          BlocProvider(
            create: (_) => AnalyticsConsentCubit(
              analytics: widget.analytics,
              settings: widget.settings,
            ),
          ),
          BlocProvider(
            create: (_) => AppLockCubit(
              auth: widget.deviceAuth,
              settings: widget.settings,
            ),
          ),
          BlocProvider(
            lazy: false,
            create: (_) {
              final cubit = AutoTrackCubit(
                platform: widget.autoTrack,
                store: AutoTrackStore(widget.settings),
                ledger: widget.ledgerRepository,
                ai: widget.cloud.ai,
              );
              _autoTrackHasItems = () =>
                  cubit.state.review.isNotEmpty ||
                  cubit.state.filled.isNotEmpty;
              return cubit;
            },
          ),
          BlocProvider(
            lazy: false,
            create: (_) {
              final cubit = SocialCubit(
                auth: widget.cloud.auth,
                ledger: widget.ledgerRepository,
                settings: widget.settings,
                repository: widget.cloud.social,
                avatarCache: widget.avatarCache ?? AvatarCache.onDevice(),
                push: widget.push,
              );
              unawaited(cubit.refresh());
              return cubit;
            },
          ),
          BlocProvider(
            lazy: false, // keeps scheduled reminders current from launch
            create: (context) => RemindersCubit(
              scheduler: widget.reminderScheduler,
              settings: widget.settings,
              ledger: context.read<LedgerCubit>(),
            ),
          ),
          BlocProvider(
            create: (_) {
              final cubit = CurrencyCubit(
                widget.regionDetector,
                widget.settings,
              );
              unawaited(cubit.detect());
              return cubit;
            },
          ),
          BlocProvider(
            lazy: false,
            create: (context) => DailyReviewCubit(
              scheduler: widget.reminderScheduler,
              settings: widget.settings,
              ledger: context.read<LedgerCubit>(),
              currency: () => context.read<CurrencyCubit>().state.currency,
            ),
          ),
        ],
        child: RecurringAutoPost(
          child: InviteRunner(
            links: widget.inviteLinks,
            onOpenFriends: () => _router.go(FriendsPage.route),
            child: PushRunner(
              push: widget.push,
              permission: widget.reminderScheduler,
              settings: widget.settings,
              onOpen: _router.go,
              onMessage: (message) {
                final context =
                    _router.routerDelegate.navigatorKey.currentContext;
                if (context != null) AppToast.show(context, message.title);
              },
              child: AutoTrackRunner(
                onOpenReview: () =>
                    unawaited(_router.push(AutoTrackPage.reviewRoute)),
                child: BlocBuilder<ThemeModeCubit, ThemeMode>(
                  builder: (context, themeMode) => MaterialApp.router(
                    title: Brand.appName,
                    debugShowCheckedModeBanner: false,
                    themeMode: themeMode,
                    theme: buildMaterialTheme(AppThemeData.light),
                    darkTheme: buildMaterialTheme(AppThemeData.dark),
                    routerConfig: _router,
                    builder: (context, child) => AppTheme(
                      data: AppThemeData.forBrightness(
                        Theme.of(context).brightness,
                      ),
                      // Respect the user's text size, but cap it so layouts stay
                      // usable.
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 2,
                        // Locked first, then the one-time analytics question.
                        child: TillyLogoIntro(
                          enabled: widget.showLogoIntro,
                          child: AppLockGate(
                            child: AnalyticsConsentGate(
                              child: child ?? const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
