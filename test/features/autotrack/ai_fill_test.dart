import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_store.dart';
import 'package:expense_tracker/features/autotrack/domain/ai_categorizer.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_autotrack_platform.dart';

final class FakeAi implements AiCategorizer {
  FakeAi(this.answer, {this.fail = false});
  final Map<String, String> answer;
  final bool fail;
  final List<List<AiItem>> calls = [];

  @override
  bool get available => true;

  @override
  Future<Map<String, String>> categorize(
    List<AiItem> items,
    List<Category> categories,
  ) async {
    calls.add(items);
    if (fail) throw Exception('offline');
    return answer;
  }
}

const wallet = Wallet(
  id: 'w1',
  name: 'Monzo',
  type: WalletType.bank,
  openingBalance: Money(0, Currency.gbp),
);

CapturedNotification note(String text, String key) => CapturedNotification(
  key: key,
  packageName: 'bank',
  appName: 'Bank',
  title: '',
  text: text,
  postedAt: DateTime(2026, 11, 29, 12),
);

void main() {
  late FakeAutoTrackPlatform platform;
  late InMemoryLedgerRepository ledger;
  late AutoTrackStore store;

  AutoTrackCubit make(AiCategorizer ai) =>
      AutoTrackCubit(platform: platform, store: store, ledger: ledger, ai: ai);

  setUp(() async {
    platform = FakeAutoTrackPlatform();
    ledger = InMemoryLedgerRepository(
      seed: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
    );
    store = AutoTrackStore(InMemorySettingsStore());
    await store.saveLinks({'bank': 'w1'});
  });

  test('nothing is sent until the user allows it', () async {
    final ai = FakeAi({'zorblax': 'food'});
    final cubit = make(ai);
    platform.pending.add(note('Paid £4.00 at Zorblax', 'k1'));
    await cubit.process();
    expect(ai.calls, isEmpty);
    expect(cubit.state.review, hasLength(1));
    await cubit.close();
  });

  test('once allowed, unknown merchants are sent once and filled in', () async {
    final ai = FakeAi({'zorblax': 'food'});
    final cubit = make(ai);
    await cubit.setAiEnabled(enabled: true);
    platform.pending
      ..add(note('Paid £4.00 at Zorblax', 'k1'))
      ..add(note('Paid £5.00 at Zorblax', 'k2'));
    await cubit.process();
    expect(ai.calls.single.map((i) => i.text), ['Zorblax']);
    expect(cubit.state.review, isEmpty);
    expect(cubit.state.filled.values, everyElement(startsWith('ai:')));
    expect(
      ledger.current.transactions.map((t) => t.categoryId),
      everyElement('food'),
    );
    // Confirming teaches it, so the next one needs no AI.
    await cubit.confirmAll();
    expect(store.rules['zorblax'], 'food');
    await cubit.close();
  });

  test('a wrong-type or unknown category is ignored', () async {
    final ai = FakeAi({'zorblax': 'salary'});
    final cubit = make(ai);
    await cubit.setAiEnabled(enabled: true);
    platform.pending.add(note('Paid £4.00 at Zorblax', 'k1'));
    await cubit.process();
    expect(cubit.state.review, hasLength(1));
    await cubit.close();
  });

  test('when Gemini fails, payments wait under Needs category', () async {
    final ai = FakeAi(const {}, fail: true);
    final cubit = make(ai);
    await cubit.setAiEnabled(enabled: true);
    platform.pending.add(note('Paid £4.00 at Zorblax', 'k1'));
    await cubit.process();
    expect(cubit.state.review, hasLength(1));
    await cubit.close();
  });

  test('without the server the switch is hidden and off', () async {
    final cubit = make(const NoAiCategorizer());
    expect(cubit.state.aiAvailable, isFalse);
    await cubit.setAiEnabled(enabled: true);
    expect(cubit.state.aiEnabled, isFalse);
    await cubit.close();
  });
}
