import 'package:flutter_bloc/flutter_bloc.dart';

/// One-tap privacy mode: when on, every amount in the app is masked, so the
/// app can be opened in public without showing balances.
///
/// In-memory for now; persisted in Phase 2.
class PrivacyModeCubit extends Cubit<bool> {
  PrivacyModeCubit() : super(false);

  void toggle() => emit(!state);

  void set({required bool hidden}) {
    if (hidden != state) emit(hidden);
  }
}
