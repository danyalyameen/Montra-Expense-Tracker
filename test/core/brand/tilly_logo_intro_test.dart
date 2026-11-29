import 'package:expense_tracker/core/design_system/brand/tilly_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app({bool enabled = true}) => MaterialApp(
    home: TillyLogoIntro(
      enabled: enabled,
      child: const Scaffold(body: Text('Home')),
    ),
  );

  testWidgets('plays over the app, then reveals it', (tester) async {
    await tester.pumpWidget(app());
    expect(find.text('Tilly'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    await tester.pump(TillyLogoIntro.duration ~/ 2);
    expect(find.text('Tilly'), findsOneWidget, reason: 'still playing');

    await tester.pumpAndSettle();
    expect(find.text('Tilly'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a tap skips to the end', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(const Offset(400, 300));
    // The exit takes under half a second instead of the full intro.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Tilly'), findsNothing);
  });

  testWidgets('with reduce motion it only fades', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: app(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Tilly'), findsNothing);
  });

  testWidgets('off: the app shows straight away', (tester) async {
    await tester.pumpWidget(app(enabled: false));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Tilly'), findsNothing);
  });
}
