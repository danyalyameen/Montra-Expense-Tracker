import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/transactions/presentation/search/transaction_search.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Finds any transaction, from any month, as you type.
class SearchPage extends StatefulWidget {
  const SearchPage({this.now, super.key});

  final DateTime? now;

  /// Enough for any real search; keeps a vague one ("a") fast to show.
  static const int maxResults = 200;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final query = _controller.text.trim();
    final results = searchTransactions(ledger, query);
    final shown = results.take(SearchPage.maxResults).toList();
    final styles = context.textStyles;

    return DetailScaffold(
      title: 'Search',
      children: [
        _SearchField(
          controller: _controller,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (query.isEmpty)
          const EmptyState(
            icon: AppIcons.search,
            title: 'Search every transaction',
            message: 'By description, category, wallet or amount.',
          )
        else if (results.isEmpty)
          EmptyState(
            icon: AppIcons.searchEmpty,
            title: 'No results',
            message: 'Nothing matches “$query”.',
          )
        else ...[
          Semantics(
            liveRegion: true,
            child: Text(
              results.length > shown.length
                  ? 'Showing the ${shown.length} most recent of '
                        '${results.length} results'
                  : results.length == 1
                  ? '1 result'
                  : '${results.length} results',
              style: styles.footnote,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          GroupedTransactionList(
            transactions: shown,
            ledger: ledger,
            now: widget.now,
            onTap: (t) => context.push(AppRoutes.transactionDetails(t.id)),
          ),
        ],
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return GlassSurface(
      blur: true,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      padding: const EdgeInsets.only(left: AppSpacing.lg),
      child: Row(
        children: [
          Icon(AppIcons.search, color: colors.labelSecondary, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: styles.body,
              decoration: InputDecoration(
                hintText: 'Search transactions',
                hintStyle: styles.body.copyWith(color: colors.labelSecondary),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.md + 2,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GlassIconButton(
              icon: AppIcons.clear,
              semanticLabel: 'Clear search',
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            )
          else
            const SizedBox(width: AppSpacing.lg),
        ],
      ),
    );
  }
}
