import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// Detector whose result is released manually, to test races.
class _ControlledDetector implements RegionDetector {
  final Completer<String?> completer = Completer<String?>();

  @override
  Future<String?> detectCountryCode() => completer.future;
}

void main() {
  test('starts on the fallback currency', () {
    expect(
      CurrencyCubit(FakeRegionDetector('PK')).state,
      const CurrencyState.initial(),
    );
  });

  blocTest<CurrencyCubit, CurrencyState>(
    'picks the currency of the detected country',
    build: () => CurrencyCubit(FakeRegionDetector('PK')),
    act: (cubit) => cubit.detect(),
    expect: () => [
      const CurrencyState(
        currency: Currency.pkr,
        source: CurrencySource.detected,
        countryCode: 'PK',
      ),
    ],
  );

  blocTest<CurrencyCubit, CurrencyState>(
    'keeps the fallback when the country is unknown',
    build: () => CurrencyCubit(FakeRegionDetector(null)),
    act: (cubit) => cubit.detect(),
    expect: () => [
      const CurrencyState(
        currency: Currency.fallback,
        source: CurrencySource.fallback,
      ),
    ],
  );

  blocTest<CurrencyCubit, CurrencyState>(
    'never overrides a currency the user chose',
    build: () => CurrencyCubit(FakeRegionDetector('JP')),
    act: (cubit) async {
      cubit.select(Currency.eur);
      await cubit.detect();
    },
    expect: () => [
      const CurrencyState(
        currency: Currency.eur,
        source: CurrencySource.manual,
      ),
    ],
  );

  test('a choice made while detection runs wins', () async {
    final detector = _ControlledDetector();
    final cubit = CurrencyCubit(detector);
    final detection = cubit.detect();

    cubit.select(Currency.gbp);
    detector.completer.complete('PK');
    await detection;

    expect(cubit.state.currency, Currency.gbp);
    expect(cubit.state.source, CurrencySource.manual);
    await cubit.close();
  });
}
