import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/theme/material_theme.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class App extends StatefulWidget {
  const App({this.initialLocation = AppRoutes.home, super.key});

  final String initialLocation;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final GoRouter _router = createRouter(
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ThemeModeCubit(),
      child: BlocBuilder<ThemeModeCubit, ThemeMode>(
        builder: (context, themeMode) => MaterialApp.router(
          title: Brand.appName,
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: buildMaterialTheme(AppThemeData.light),
          darkTheme: buildMaterialTheme(AppThemeData.dark),
          routerConfig: _router,
          builder: (context, child) => AppTheme(
            data: AppThemeData.forBrightness(Theme.of(context).brightness),
            // Respect the user's text size, but cap it so layouts stay usable.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
