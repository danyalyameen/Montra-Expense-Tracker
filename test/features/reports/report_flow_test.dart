import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/features/reports/presentation/report_charts.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  const tall = Size(390, 3200);

  testWidgets('the Transactions banner opens the financial report', (
    tester,
  ) async {
    await tester.pumpApp(
      size: tall,
      ledger: sampleLedger(),
      initialLocation: AppRoutes.transactions,
    );
    await tester.tap(find.bySemanticsLabel('See your financial report'));
    await tester.pumpAndSettle();

    expect(find.text('Financial report'), findsOneWidget);
    expect(find.text('Net cash flow'), findsOneWidget);
    expect(find.byType(CashFlowChart), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('End of month forecast'), findsOneWidget);
    // 3000 income, 45 expense.
    expect(find.text('You kept 99% of your income'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget); // all spending is food
  });

  testWidgets('tapping a Home total opens the report', (tester) async {
    await tester.pumpApp(size: tall, ledger: sampleLedger());
    await tester.tap(find.bySemanticsLabel('Income this month'));
    await tester.pumpAndSettle();
    expect(find.text('Financial report'), findsOneWidget);
  });

  testWidgets('an empty month explains itself and has no forecast', (
    tester,
  ) async {
    final now = DateTime.now();
    await tester.pumpApp(
      size: tall,
      initialLocation: AppRoutes.report(DateTime(now.year, now.month - 2)),
    );
    expect(find.textContaining('No activity in'), findsOneWidget);
    expect(find.text('End of month forecast'), findsNothing);
  });
}
