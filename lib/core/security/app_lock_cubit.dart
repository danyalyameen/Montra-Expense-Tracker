import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/security/device_auth.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final class AppLockState extends Equatable {
  const AppLockState({required this.enabled, required this.locked});

  final bool enabled;
  final bool locked;

  @override
  List<Object> get props => [enabled, locked];
}

enum AppLockChange { done, unavailable, cancelled }

/// Optional lock with the phone's fingerprint, face or PIN: locked when the
/// app starts, and again after it has been away for [grace] (a minute, so
/// sharing a file or answering a message does not lock it).
class AppLockCubit extends Cubit<AppLockState> {
  AppLockCubit({
    required this._auth,
    required this._settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(_initial(_settings));

  static const Duration grace = Duration(minutes: 1);

  final DeviceAuth _auth;
  final SettingsStore _settings;
  final DateTime Function() _clock;
  DateTime? _leftAt;
  Future<bool>? _unlocking;

  static AppLockState _initial(SettingsStore settings) {
    final on = settings.read(SettingsKeys.appLock) == 'true';
    return AppLockState(enabled: on, locked: on);
  }

  void appPaused() {
    if (state.enabled) _leftAt ??= _clock();
  }

  void appResumed() {
    final leftAt = _leftAt;
    _leftAt = null;
    if (state.enabled &&
        leftAt != null &&
        _clock().difference(leftAt) >= grace) {
      emit(const AppLockState(enabled: true, locked: true));
    }
  }

  /// Asks for the phone's lock. Repeated taps share one prompt.
  Future<bool> unlock() =>
      _unlocking ??= _unlock().whenComplete(() => _unlocking = null);

  Future<bool> _unlock() async {
    final ok = await _auth.authenticate('Unlock to see your money');
    if (ok && !isClosed) {
      emit(AppLockState(enabled: state.enabled, locked: false));
    }
    return ok;
  }

  /// Turning the lock on first checks the phone has one and that the user
  /// can pass it, so nobody locks themselves out.
  Future<AppLockChange> setEnabled({required bool enabled}) async {
    if (enabled == state.enabled) return AppLockChange.done;
    if (enabled) {
      if (!await _auth.isAvailable()) return AppLockChange.unavailable;
      if (!await _auth.authenticate('Confirm it is you to turn on app lock')) {
        return AppLockChange.cancelled;
      }
    }
    if (isClosed) return AppLockChange.cancelled;
    emit(AppLockState(enabled: enabled, locked: false));
    unawaited(_settings.write(SettingsKeys.appLock, '$enabled'));
    return AppLockChange.done;
  }
}
