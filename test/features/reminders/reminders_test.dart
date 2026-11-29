import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/reminders/domain/reminder_plan.dart';
import 'package:expense_tracker/features/reminders/presentation/reminders_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  final now = DateTime(2026, 11, 10, 10);

  RecurringRule bill(
    String id, {
    required DateTime nextDue,
    TransactionType type = TransactionType.expense,
    bool autoPost = false,
    DateTime? endsOn,
    RecurringFrequency frequency = RecurringFrequency.monthly,
  }) => RecurringRule(
    id: id,
    name: id,
    type: type,
    amount: const Money(350000, Currency.pkr),
    walletId: 'cash',
    frequency: frequency,
    nextDue: nextDue,
    autoPost: autoPost,
    endsOn: endsOn,
  );

  List<PlannedReminder> plan(List<RecurringRule> rules, {int limit = 60}) =>
      planReminders(
        rules,
        now: now,
        limit: limit,
        amountLabel: (rule) => rule.amount.format(),
      );

  group('planReminders', () {
    test('the evening before and the morning of each bill', () {
      final reminders = plan([
        bill('Internet', nextDue: DateTime(2026, 11, 14)),
      ]);
      expect(reminders.map((r) => r.at), [
        DateTime(2026, 11, 13, 18),
        DateTime(2026, 11, 14, 9),
        DateTime(2026, 12, 13, 18),
        DateTime(2026, 12, 14, 9),
      ]);
      expect(reminders.first.title, 'Internet is due tomorrow');
      expect(reminders[1].title, 'Internet is due today');
      expect(reminders[1].body, startsWith('Rs'));
      expect(reminders[1].body, endsWith('Tap to mark it paid.'));
      expect(reminders.map((r) => r.ruleId).toSet(), {'Internet'});
    });

    test('income gets nothing; auto subscriptions say they renewed', () {
      expect(
        plan([bill('Salary', nextDue: now, type: TransactionType.income)]),
        isEmpty,
      );
      final netflix = plan([
        bill('Netflix', nextDue: DateTime(2026, 11, 12), autoPost: true),
      ]);
      expect(netflix.map((r) => r.at), [
        DateTime(2026, 11, 12, 9),
        DateTime(2026, 12, 12, 9),
      ]);
      expect(netflix.first.title, 'Netflix renews today');
      expect(netflix.first.body, endsWith('recorded automatically.'));
    });

    test('free trials are flagged 3 days and 1 day before charging', () {
      final trialEnd = DateTime(2026, 11, 20, 9);
      final reminders = plan([
        RecurringRule(
          id: 'Spotify',
          name: 'Spotify',
          type: TransactionType.expense,
          amount: const Money(34900, Currency.pkr),
          walletId: 'cash',
          frequency: RecurringFrequency.monthly,
          nextDue: trialEnd,
          trialEndsOn: trialEnd,
        ),
      ]);
      expect(reminders.take(3).map((r) => (r.at, r.title)), [
        (DateTime(2026, 11, 17, 10), 'Spotify free trial ends in 3 days'),
        (DateTime(2026, 11, 19, 18), 'Spotify free trial ends tomorrow'),
        (DateTime(2026, 11, 20, 9), 'Spotify is due today'),
      ]);
      expect(reminders[1].body, contains('Cancel today'));
      // No separate "due tomorrow" on the evening the trial warning goes.
      expect(
        reminders.where((r) => r.at == DateTime(2026, 11, 19, 18)),
        hasLength(1),
      );
    });

    test('nothing in the past, and nothing after the bill ends', () {
      // Due this morning (already past) and ending before next month.
      expect(
        plan([
          bill(
            'Gym',
            nextDue: DateTime(2026, 11, 10),
            endsOn: DateTime(2026, 11, 30),
          ),
        ]),
        isEmpty,
      );
      // Overdue since last week: the next occurrence still gets reminders.
      expect(
        plan([bill('Phone', nextDue: DateTime(2026, 11, 3))]).first.at,
        DateTime(2026, 12, 2, 18),
      );
    });

    test('soonest first, capped for the iOS limit, with stable ids', () {
      final rules = [
        bill(
          'A',
          nextDue: DateTime(2026, 11, 20),
          frequency: RecurringFrequency.weekly,
        ),
        bill('B', nextDue: DateTime(2026, 11, 12)),
      ];
      final all = plan(rules);
      expect(all.first.ruleId, 'B');
      for (var i = 1; i < all.length; i++) {
        expect(all[i].at.isBefore(all[i - 1].at), isFalse);
      }
      expect(all.map((r) => r.id).toSet(), hasLength(all.length));
      expect(plan(rules).map((r) => r.id), all.map((r) => r.id));
      expect(plan(rules, limit: 3), hasLength(3));
      expect(all.every((r) => r.id >= 0 && r.id <= 0x7FFFFFFF), isTrue);
    });
  });

  group('RemindersCubit', () {
    late LedgerCubit ledger;
    late InMemoryLedgerRepository repository;
    late FakeReminderScheduler scheduler;

    Future<RemindersCubit> build({
      bool grant = true,
      Map<String, String>? settings,
      List<RecurringRule> rules = const [],
    }) async {
      repository = InMemoryLedgerRepository(
        seed: sampleLedger(currency: Currency.pkr).copyWith(recurring: rules),
      );
      ledger = LedgerCubit(repository);
      await Future<void>.delayed(Duration.zero);
      scheduler = FakeReminderScheduler(grant: grant);
      return RemindersCubit(
        scheduler: scheduler,
        settings: InMemorySettingsStore(settings),
        ledger: ledger,
        clock: () => now,
      );
    }

    tearDown(() => ledger.close());

    test('off until turned on, then asks and schedules', () async {
      final cubit = await build(
        rules: [bill('Internet', nextDue: DateTime(2026, 11, 14))],
      );
      expect(cubit.state, isFalse);
      expect(scheduler.scheduled, isEmpty);

      expect(await cubit.setEnabled(enabled: true), isTrue);
      expect(cubit.state, isTrue);
      expect(scheduler.permissionRequests, 1);
      expect(scheduler.scheduled, hasLength(4));

      await cubit.setEnabled(enabled: false);
      expect(scheduler.scheduled, isEmpty);
      await cubit.close();
    });

    test('stays off when notifications are refused', () async {
      final cubit = await build(
        grant: false,
        rules: [bill('Internet', nextDue: DateTime(2026, 11, 14))],
      );
      expect(await cubit.setEnabled(enabled: true), isFalse);
      expect(cubit.state, isFalse);
      expect(scheduler.scheduled, isEmpty);
      await cubit.close();
    });

    test('follows bills as they are added and paid', () async {
      final cubit = await build(settings: {SettingsKeys.billReminders: 'true'});
      expect(cubit.state, isTrue); // remembered
      await Future<void>.delayed(Duration.zero);
      expect(scheduler.scheduled, isEmpty);

      final internet = bill('Internet', nextDue: DateTime(2026, 11, 14));
      await ledger.saveRecurring(internet);
      await Future<void>.delayed(Duration.zero);
      expect(scheduler.scheduled.first.at, DateTime(2026, 11, 13, 18));

      // Paying moves the bill to next month, and the reminders with it.
      await ledger.saveRecurring(
        internet.copyWith(nextDue: DateTime(2026, 12, 14)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(scheduler.scheduled.first.at, DateTime(2026, 12, 13, 18));
      await cubit.close();
    });
  });

  group('in the app', () {
    testWidgets('Profile turns reminders on', (tester) async {
      final scheduler = FakeReminderScheduler();
      await tester.pumpApp(
        size: const Size(390, 1600),
        initialLocation: AppRoutes.profile,
        reminderScheduler: scheduler,
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(scheduler.permissionRequests, 1);
      expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    });

    testWidgets('explains when notifications are refused', (tester) async {
      await tester.pumpApp(
        size: const Size(390, 1600),
        initialLocation: AppRoutes.profile,
        reminderScheduler: FakeReminderScheduler(grant: false),
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.text('Notifications are off'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    });

    testWidgets('tapping a reminder opens upcoming payments', (tester) async {
      final scheduler = FakeReminderScheduler();
      await tester.pumpApp(reminderScheduler: scheduler);
      expect(find.text('Dashboard'), findsOneWidget);

      scheduler.tapController.add('Internet');
      await tester.pumpAndSettle();
      expect(find.text('Planning'), findsOneWidget);
      expect(find.text('Add recurring payment'), findsOneWidget);
    });
  });
}
