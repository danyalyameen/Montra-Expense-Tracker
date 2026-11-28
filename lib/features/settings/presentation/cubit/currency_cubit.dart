import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/money/currency.dart';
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
/// In-memory for now; persisted to the local database in Phase 2 so the
/// detection only runs until the user makes a choice. Each wallet will also
/// carry its own currency for multi-currency accounts.
class CurrencyCubit extends Cubit<CurrencyState> {
  CurrencyCubit(this._regionDetector) : super(const CurrencyState.initial());

  final RegionDetector _regionDetector;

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
  }
}
