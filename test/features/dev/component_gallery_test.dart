import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('settings opens the component gallery in dev builds', (
    tester,
  ) async {
    await tester.pumpApp(initialLocation: AppRoutes.settings);
    await tester.tap(find.text('Component gallery'));
    // The skeleton shimmer repeats forever, so pump frames for a fixed time
    // instead of waiting for the page to settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Rolling numbers'), findsOneWidget);
    expect(find.byType(Skeleton), findsOneWidget);
  });

  testWidgets('gallery toggles between loading and content', (tester) async {
    await tester.pumpApp(
      size: const Size(390, 2400),
      initialLocation: AppRoutes.componentGallery,
      settle: false,
    );

    await tester.tap(find.text('Show content'));
    await tester.pumpAndSettle();
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Groceries'), findsOneWidget);
  });

  testWidgets('gallery balance rolls when adding money', (tester) async {
    await tester.pumpApp(
      size: const Size(390, 2400),
      initialLocation: AppRoutes.componentGallery,
      settle: false,
    );
    expect(find.bySemanticsLabel(r'$2,480.50'), findsOneWidget);

    await tester.tap(find.text('Add 12.50'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.bySemanticsLabel(r'$2,493.00'), findsOneWidget);
  });
}
