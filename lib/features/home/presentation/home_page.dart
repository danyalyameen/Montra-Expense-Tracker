import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:flutter/widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageScaffold(
      title: 'Home',
      subtitle: 'Your money at a glance',
      children: [
        FeaturePlaceholder(
          icon: AppIcons.wallet,
          message: 'Balance, spending summary and recent activity live here.',
        ),
      ],
    );
  }
}
