import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Region detector that returns a fixed country.
class FakeRegionDetector implements RegionDetector {
  FakeRegionDetector(this.countryCode);

  final String? countryCode;

  @override
  Future<String?> detectCountryCode() async => countryCode;
}

extension PumpApp on WidgetTester {
  /// Pumps the whole app at [size] logical pixels.
  Future<void> pumpApp({
    Size size = const Size(390, 844),
    String? country = 'US',
    String initialLocation = AppRoutes.home,
    AppConfig config = const AppConfig.local(),

    /// Pages with endless animations (skeleton shimmer) never settle; pass
    /// `false` and pump frames manually instead.
    bool settle = true,
  }) async {
    view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(view.reset);
    await pumpWidget(
      App(
        config: config,
        regionDetector: FakeRegionDetector(country),
        initialLocation: initialLocation,
      ),
    );
    if (settle) {
      await pumpAndSettle();
    } else {
      await pump();
      await pump(const Duration(milliseconds: 600));
    }
  }

  /// Pumps a single widget with the app theme and the providers that design
  /// system components need.
  Future<void> pumpComponent(
    Widget child, {
    PrivacyModeCubit? privacy,
    bool reduceMotion = false,
  }) async {
    await pumpWidget(
      BlocProvider<PrivacyModeCubit>(
        create: (_) => privacy ?? PrivacyModeCubit(),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: AppTheme(
              data: AppThemeData.light,
              child: Scaffold(body: Center(child: child)),
            ),
          ),
        ),
      ),
    );
  }
}
