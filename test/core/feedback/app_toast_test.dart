import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<BuildContext> pump(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppTheme(data: AppThemeData.light, child: child!),
        home: Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.expand());
          },
        ),
      ),
    );
    return ctx;
  }

  testWidgets('shows, then leaves on its own', (tester) async {
    final context = await pump(tester);
    AppToast.show(context, 'Expense saved');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Expense saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Expense saved'), findsNothing);
  });

  testWidgets('a new one replaces the last', (tester) async {
    final context = await pump(tester);
    AppToast.show(context, 'First');
    await tester.pump(const Duration(milliseconds: 100));
    AppToast.show(context, 'Second');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('a tap dismisses it', (tester) async {
    final context = await pump(tester);
    AppToast.show(context, 'Backup saved');
    // Built, then its animation starts on the next frame.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Backup saved'));
    await tester.pumpAndSettle();
    expect(find.text('Backup saved'), findsNothing);
  });
}
