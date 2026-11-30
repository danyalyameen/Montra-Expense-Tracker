import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Which balance Home shows first: null for all wallets together, or one
/// wallet's id. Remembered across launches and kept in backups.
class HomeWalletCubit extends Cubit<String?> {
  HomeWalletCubit(this._settings)
    : super(_settings.read(SettingsKeys.homeWallet));

  final SettingsStore _settings;

  void select(String? walletId) {
    if (walletId == state) return;
    emit(walletId);
    unawaited(_settings.write(SettingsKeys.homeWallet, walletId));
  }
}
