import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:flutter/widgets.dart';

class BudgetsPage extends StatelessWidget {
  const BudgetsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageScaffold(
      title: 'Budgets',
      children: [
        FeaturePlaceholder(
          icon: AppIcons.budgets,
          message:
              'Monthly budgets per category, with alerts before you '
              'overspend.',
        ),
      ],
    );
  }
}
