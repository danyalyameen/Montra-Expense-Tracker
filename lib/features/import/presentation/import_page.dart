import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/sharing/file_sharer.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/import/domain/import_planner.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/profile/presentation/wallets_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Import a bank statement (CSV, OFX/QFX or QIF) into a wallet. Categories
/// are filled in on the phone and the result is listed under Review for a
/// quick check.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key});

  static const String route = '/import';

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  String? _text;
  String? _error;
  String? _walletId;
  bool _flip = false;
  bool _busy = false;

  Wallet? _walletIn(LedgerState ledger) {
    final wallets = ledger.wallets;
    return wallets.where((w) => w.id == _walletId).firstOrNull ??
        wallets.where((w) => w.type != WalletType.cash).firstOrNull ??
        wallets.firstOrNull;
  }

  Future<void> _choose() async {
    final files = context.read<FileSharer>();
    String? text;
    try {
      text = await files.pickText(
        extensions: const ['csv', 'ofx', 'qfx', 'qif', 'txt'],
      );
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not open the file. Please try again.');
      }
      return;
    }
    if (text == null || !mounted) return;
    setState(() {
      _text = text;
      _error = null;
      _flip = false;
    });
  }

  Future<void> _pickWallet() async {
    final ledger = context.read<LedgerCubit>();
    if (ledger.state.wallets.isEmpty) {
      await showAddWalletSheet(context);
      if (mounted) setState(() {});
      return;
    }
    final id = await showWalletPicker(
      context,
      ledger: ledger.state,
      selectedId: _walletIn(ledger.state)?.id,
      title: 'Import into',
    );
    if (id != null && mounted) setState(() => _walletId = id);
  }

  Future<void> _import(ImportPlan plan) async {
    if (_busy) return;
    setState(() => _busy = true);
    await context.read<AutoTrackCubit>().addImported(plan.items);
    if (!mounted) return;
    AppToast.show(
      context,
      'Imported ${plan.items.length} '
      '${plan.items.length == 1 ? 'transaction' : 'transactions'}',
    );
    context.pushReplacement(AutoTrackPage.reviewRoute);
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final wallet = _walletIn(ledger);
    final text = _text;

    if (wallet == null || text == null) {
      return DetailScaffold(
        title: 'Import transactions',
        bottom: wallet == null
            ? AppButton(
                label: 'Add your bank wallet first',
                icon: AppIcons.add,
                expanded: true,
                onPressed: _pickWallet,
              )
            : AppButton(
                label: 'Choose a statement file',
                icon: AppIcons.attachment,
                expanded: true,
                onPressed: _choose,
              ),
        children: [_Intro(error: _error)],
      );
    }

    final Statement statement;
    try {
      statement = StatementParser.parse(text, wallet.openingBalance.currency);
    } on StatementFormatException catch (e) {
      return DetailScaffold(
        title: 'Import transactions',
        bottom: AppButton(
          label: 'Choose another file',
          icon: AppIcons.attachment,
          expanded: true,
          onPressed: _choose,
        ),
        children: [_Intro(error: e.message)],
      );
    }
    final rows = _flip
        ? [for (final r in statement.rows) r.flipped()]
        : statement.rows;
    final plan = ImportPlanner.plan(
      rows: rows,
      wallet: wallet,
      ledger: ledger.snapshot,
      rules: context.read<AutoTrackCubit>().rules,
    );
    final currency = wallet.openingBalance.currency;
    final styles = context.textStyles;
    final colors = context.colors;
    final dates = [for (final i in plan.items) i.transaction.occurredAt]
      ..sort();
    final count = plan.items.length;

    return DetailScaffold(
      title: 'Import transactions',
      bottom: AppButton(
        label: count == 0
            ? 'Nothing new to import'
            : 'Import $count ${count == 1 ? 'transaction' : 'transactions'}',
        icon: AppIcons.check,
        expanded: true,
        loading: _busy,
        onPressed: count == 0 ? null : () => _import(plan),
      ),
      children: [
        PickerField(
          label: 'Into wallet',
          value: wallet.name,
          leading: CategoryTile(
            icon: wallet.type.icon,
            color: colors.accent,
            size: 34,
          ),
          onTap: _pickWallet,
        ),
        const SizedBox(height: AppSpacing.lg),
        GlassSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count new from your ${statement.format} file',
                style: styles.headline.copyWith(fontWeight: FontWeight.w600),
              ),
              if (dates.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${DateFormat.yMMMd().format(dates.first)} – '
                  '${DateFormat.yMMMd().format(dates.last)}',
                  style: styles.subheadline,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _Total(
                      label: 'Spent',
                      amount: Money(-plan.spent, currency),
                    ),
                  ),
                  Expanded(
                    child: _Total(
                      label: 'Received',
                      amount: Money(plan.received, currency),
                    ),
                  ),
                ],
              ),
              for (final note in [
                if (plan.duplicates > 0)
                  '${plan.duplicates} already in this wallet, skipped',
                if (statement.otherCurrency > 0)
                  '${statement.otherCurrency} in another currency, skipped',
                if (statement.unreadable > 0)
                  '${statement.unreadable} without a date or amount, skipped',
              ]) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  note,
                  style: styles.footnote.copyWith(color: colors.labelSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        GroupedSection(
          children: [
            GroupedRow(
              icon: AppIcons.swap,
              title: 'Spending shows as income',
              subtitle:
                  'Some banks write money out as a plus. Turn this on if '
                  'the totals above look the wrong way round.',
              trailing: Switch.adaptive(
                value: _flip,
                onChanged: (v) => setState(() => _flip = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (count > 0)
          GroupedSection(
            header: 'Preview',
            children: [
              for (final i in plan.items.take(30))
                GroupedRow(
                  leading: _tile(ledger, i.transaction),
                  title: i.transaction.note,
                  subtitle:
                      '${ledger.categoryById(i.transaction.categoryId)?.name ?? 'Other'}'
                      ' · ${DateFormat.MMMd().format(i.transaction.occurredAt)}',
                  trailing: i.transaction.type == TransactionType.income
                      ? AmountText(
                          i.transaction.amount,
                          colorBySign: true,
                          showPlusSign: true,
                        )
                      : AmountText(-i.transaction.amount, colorBySign: true),
                ),
            ],
          ),
        if (count > 30)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              'and ${count - 30} more',
              textAlign: TextAlign.center,
              style: styles.footnote.copyWith(color: colors.labelSecondary),
            ),
          ),
      ],
    );
  }

  Widget _tile(LedgerState ledger, LedgerTransaction t) {
    final c = ledger.categoryById(t.categoryId);
    return c == null
        ? CategoryTile(
            icon: AppIcons.tag,
            color: context.colors.accent,
            size: 34,
          )
        : CategoryTile.forCategory(c, size: 34);
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.amount});

  final String label;
  final Money amount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.textStyles.footnote),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: AmountText(amount, colorBySign: true),
      ),
    ],
  );
}

class _Intro extends StatelessWidget {
  const _Intro({this.error});

  final String? error;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.accent.withValues(alpha: 0.14),
            ),
            child: Text(
              n,
              style: styles.footnote.copyWith(
                color: colors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: styles.callout)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'See where your money went from day one: bring in your past '
          'transactions from your bank.',
          style: styles.subheadline,
        ),
        const SizedBox(height: AppSpacing.xl),
        GlassSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              step(
                '1',
                "In your bank's app or website, download your transaction "
                    'history as CSV, OFX, QFX or QIF.',
              ),
              step('2', 'Choose the file here and the wallet it belongs to.'),
              step(
                '3',
                'Tilly fills in the categories on your phone. Check them '
                    'under Review; it remembers your changes.',
              ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(error!, style: styles.callout.copyWith(color: colors.expense)),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'The file is read on your phone and is not uploaded anywhere.',
          style: styles.footnote.copyWith(color: colors.labelSecondary),
        ),
      ],
    );
  }
}
