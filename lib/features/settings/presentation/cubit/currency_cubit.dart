import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum CurrencySource {
  /// Nothing detected yet, or the region is unknown.
  fallback,

  /// Picked automatically from the user's country.
  detected,

  /// Chosen by the user; never overwritten by detection.
  manual,
}

final class CurrencyState extends Equatable {
  const CurrencyState({
    required this.currency,
    required this.source,
    this.countryCode,
  });

  const CurrencyState.initial()
    : currency = Currency.fallback,
      source = CurrencySource.fallback,
      countryCode = null;

  final Currency currency;
  final CurrencySource source;

  /// The detected country, e.g. `PK`.
  final String? countryCode;

  @override
  List<Object?> get props => [currency, source, countryCode];
}

/// The user's primary currency: detected from their country on first launch
/// so they never have to set it, and changeable in Settings.
///
/// A manual choice is saved and restored on every launch; until then the
/// currency follows the detected region.
class CurrencyCubit extends Cubit<CurrencyState> {
  CurrencyCubit(this._regionDetector, [SettingsStore? settings])
    : _settings = settings ?? InMemorySettingsStore(),
      super(_restore(settings));

  final RegionDetector _regionDetector;
  final SettingsStore _settings;

  /// A currency the user picked earlier wins over detection, forever.
  static CurrencyState _restore(SettingsStore? settings) {
    final saved = Currency.tryParse(
      settings?.read(SettingsKeys.currency) ?? '',
    );
    return saved == null
        ? const CurrencyState.initial()
        : CurrencyState(currency: saved, source: CurrencySource.manual);
  }

  Future<void> detect() async {
    if (state.source == CurrencySource.manual) return;
    final country = await _regionDetector.detectCountryCode();
    // The user may have picked a currency while detection was running.
    if (isClosed || state.source == CurrencySource.manual) return;

    final currency = Currency.forCountry(country);
    emit(
      CurrencyState(
        currency: currency ?? Currency.fallback,
        source: currency == null
            ? CurrencySource.fallback
            : CurrencySource.detected,
        countryCode: country,
      ),
    );
  }

  void select(Currency currency) {
    emit(
      CurrencyState(
        currency: currency,
        source: CurrencySource.manual,
        countryCode: state.countryCode,
      ),
    );
    unawaited(_settings.write(SettingsKeys.currency, currency.code));
  }
}
