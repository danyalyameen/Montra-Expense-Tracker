import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:flutter/widgets.dart';

class TransactionsPage extends StatelessWidget {
  const TransactionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageScaffold(
      title: 'Transactions',
      children: [
        FeaturePlaceholder(
          icon: AppIcons.transactions,
          message: 'Income, expenses and transfers with search and filters.',
        ),
      ],
    );
  }
}
