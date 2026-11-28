import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Lists every currency in use, with a search field and a preview of how
/// amounts will look in the user's locale.
class CurrencyPickerPage extends StatefulWidget {
  const CurrencyPickerPage({super.key});

  @override
  State<CurrencyPickerPage> createState() => _CurrencyPickerPageState();
}

class _CurrencyPickerPageState extends State<CurrencyPickerPage> {
  String _query = '';

  static const Money _sample = Money(123450, Currency.usd);

  List<Currency> get _results {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return Currency.all;
    return [
      for (final currency in Currency.all)
        if (currency.code.toLowerCase().contains(query) ||
            currency.name.toLowerCase().contains(query))
          currency,
    ];
  }

  /// The sample amount (1,234.50) in [currency], respecting its decimals.
  String _preview(Currency currency) => Money(
    _sample.minorUnits *
        currency.minorUnitsPerMajor ~/
        _sample.currency.minorUnitsPerMajor,
    currency,
  ).format();

  void _select(Currency currency) {
    context.read<CurrencyCubit>().select(currency);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CurrencyCubit>().state;
    final suggested = Currency.forCountry(state.countryCode);
    final results = _results;
    final colors = context.colors;

    Widget row(Currency currency) => GroupedRow(
      key: ValueKey(currency.code),
      leading: SizedBox(
        width: 44,
        child: Text(
          currency.code,
          style: context.textStyles.headline.copyWith(color: colors.accent),
        ),
      ),
      title: currency.name,
      subtitle: _preview(currency),
      trailing: currency == state.currency
          ? Icon(AppIcons.check, color: colors.accent, size: 20)
          : null,
      onTap: () => _select(currency),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Currency'),
        backgroundColor: colors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.huge),
        children: [
          ResponsiveContent(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search currencies',
                  prefixIcon: const Icon(AppIcons.search, size: 20),
                  filled: true,
                  fillColor: colors.backgroundElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          if (_query.isEmpty && suggested != null) ...[
            ResponsiveContent(
              child: GroupedSection(
                header: 'Suggested for your region',
                children: [row(suggested)],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
          ResponsiveContent(
            child: results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxl),
                    child: Text(
                      'No currency matches "$_query".',
                      style: context.textStyles.subheadline,
                      textAlign: TextAlign.center,
                    ),
                  )
                : GroupedSection(
                    header: _query.isEmpty ? 'All currencies' : 'Results',
                    children: [for (final currency in results) row(currency)],
                  ),
          ),
        ],
      ),
    );
  }
}
