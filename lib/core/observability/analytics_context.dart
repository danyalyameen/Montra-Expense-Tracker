import 'dart:async';

import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

extension AnalyticsContext on BuildContext {
  /// Records [event] if analytics is available here; never throws.
  void track(
    AnalyticsEvent event, [
    Map<String, Object> properties = const {},
  ]) {
    final Analytics analytics;
    try {
      analytics = read<Analytics>();
    } on ProviderNotFoundException {
      return;
    }
    unawaited(analytics.track(event, properties: properties));
  }
}
