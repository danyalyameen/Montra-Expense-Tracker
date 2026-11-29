import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/security/app_lock_cubit.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('AppLockCubit', () {
    var now = DateTime(2026, 11, 29, 10);

    AppLockCubit cubit({
      bool on = false,
      bool available = true,
      bool passes = true,
      InMemorySettingsStore? settings,
    }) => AppLockCubit(
      auth: FakeDeviceAuth(available: available, passes: passes),
      settings:
          settings ??
          InMemorySettingsStore({if (on) SettingsKeys.appLock: 'true'}),
      clock: () => now,
    );

    test('off by default; on and locked at launch when turned on', () {
      expect(cubit().state, const AppLockState(enabled: false, locked: false));
      expect(
        cubit(on: true).state,
        const AppLockState(enabled: true, locked: true),
      );
    });

    test('turning it on needs a phone lock the user can pass', () async {
      expect(
        await cubit(available: false).setEnabled(enabled: true),
        AppLockChange.unavailable,
      );
      final refused = cubit(passes: false);
      expect(await refused.setEnabled(enabled: true), AppLockChange.cancelled);
      expect(refused.state.enabled, isFalse);

      final settings = InMemorySettingsStore();
      final lock = cubit(settings: settings);
      expect(await lock.setEnabled(enabled: true), AppLockChange.done);
      expect(lock.state, const AppLockState(enabled: true, locked: false));
      expect(settings.read(SettingsKeys.appLock), 'true');
    });

    test('locks again only after a minute away', () async {
      final lock = cubit(on: true);
      expect(await lock.unlock(), isTrue);
      expect(lock.state.locked, isFalse);

      lock.appPaused();
      now = now.add(const Duration(seconds: 30)); // sharing a file
      lock.appResumed();
      expect(lock.state.locked, isFalse);

      lock.appPaused();
      now = now.add(const Duration(minutes: 2));
      lock.appResumed();
      expect(lock.state.locked, isTrue);
    });

    test('a failed attempt stays locked', () async {
      final lock = cubit(on: true, passes: false);
      expect(await lock.unlock(), isFalse);
      expect(lock.state.locked, isTrue);
    });
  });

  group('in the app', () {
    testWidgets('a locked app shows nothing until unlocked', (tester) async {
      await tester.pumpApp(
        ledger: sampleLedger(),
        settings: InMemorySettingsStore({SettingsKeys.appLock: 'true'}),
        deviceAuth: const FakeDeviceAuth(passes: false),
      );
      expect(find.text('Tilly is locked'), findsOneWidget);
      // The dashboard is there but hidden from screen readers and taps.
      expect(find.bySemanticsLabel('Add transaction'), findsNothing);
    });

    testWidgets('unlocks straight away when the phone lock passes', (
      tester,
    ) async {
      await tester.pumpApp(
        settings: InMemorySettingsStore({SettingsKeys.appLock: 'true'}),
      );
      expect(find.text('Tilly is locked'), findsNothing);
      expect(find.text('Dashboard'), findsOneWidget);
    });

    testWidgets('Profile explains when the phone has no lock', (tester) async {
      await tester.pumpApp(
        size: const Size(390, 1800),
        initialLocation: AppRoutes.profile,
        deviceAuth: const FakeDeviceAuth(available: false),
      );
      // Bill reminders, Daily review, then App lock.
      await tester.tap(find.byType(Switch).at(2));
      await tester.pumpAndSettle();
      expect(find.text('Set a screen lock first'), findsOneWidget);
    });
  });
}
