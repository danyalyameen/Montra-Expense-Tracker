import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Rounded square with a tinted background and a colored icon.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    required this.icon,
    required this.color,
    this.size = 46,
    super.key,
  });

  factory CategoryTile.forCategory(Category category, {double size = 46}) =>
      CategoryTile(
        icon: AppIcons.category(category.iconKey),
        color: category.tint,
        size: size,
      );

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.appTheme.isDark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.48, color: color),
    );
  }
}

/// One transaction: category icon, title, note, signed amount and time.
class TransactionRow extends StatelessWidget {
  const TransactionRow({
    required this.transaction,
    required this.ledger,
    this.onTap,
    super.key,
  });

  final LedgerTransaction transaction;
  final LedgerState ledger;
  final VoidCallback? onTap;

  static String titleFor(LedgerTransaction t, LedgerState ledger) {
    if (t.type == TransactionType.transfer) {
      final from = ledger.walletById(t.walletId)?.name ?? 'Wallet';
      final to = ledger.walletById(t.toWalletId)?.name ?? 'Wallet';
      return '$from → $to';
    }
    return ledger.categoryById(t.categoryId)?.name ?? t.type.label;
  }

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final colors = context.colors;
    final styles = context.textStyles;
    final category = ledger.categoryById(t.categoryId);
    final subtitle = t.note.isNotEmpty
        ? t.note
        : t.type == TransactionType.transfer
        ? 'Transfer'
        : ledger.walletById(t.walletId)?.name ?? '';

    final amount = switch (t.type) {
      TransactionType.income => AmountText(
        t.amount,
        colorBySign: true,
        showPlusSign: true,
      ),
      TransactionType.expense => AmountText(-t.amount, colorBySign: true),
      TransactionType.transfer => AmountText(
        t.amount,
        style: styles.amount.copyWith(color: colors.transfer),
      ),
    };

    final time = Text(
      DateFormat.jm().format(t.occurredAt),
      style: styles.caption,
    );
    final details = <Widget>[
      Text(
        titleFor(t, ledger),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: styles.callout.copyWith(fontWeight: FontWeight.w600),
      ),
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xxs),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: styles.footnote,
        ),
      ],
    ];
    // With very large text the amount moves under the title, so neither
    // is squeezed off the screen.
    final largeText = MediaQuery.textScalerOf(context).scale(10) >= 15;

    return PressableScale(
      onPressed: onTap,
      pressedScale: 0.98,
      haptic: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            if (category != null)
              CategoryTile.forCategory(category)
            else
              CategoryTile(icon: t.type.icon, color: t.type.color(colors)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...details,
                  if (largeText) ...[
                    const SizedBox(height: AppSpacing.xs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: amount,
                    ),
                    time,
                  ],
                ],
              ),
            ),
            if (!largeText) ...[
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  amount,
                  const SizedBox(height: AppSpacing.xxs),
                  time,
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Glass card holding rows separated by hairlines.
class GlassList extends StatelessWidget {
  const GlassList({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final separator = context.colors.separator;
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xxl),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 74, right: 16),
                  child: Container(height: 0.5, color: separator),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Transactions grouped under "Today", "Yesterday" and dated headers.
class GroupedTransactionList extends StatelessWidget {
  const GroupedTransactionList({
    required this.transactions,
    required this.ledger,
    required this.onTap,
    this.now,
    super.key,
  });

  final List<LedgerTransaction> transactions;
  final LedgerState ledger;
  final ValueChanged<LedgerTransaction> onTap;
  final DateTime? now;

  static String dayLabel(DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(day.year, day.month, day.day);
    final difference = today.difference(date).inDays;
    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';
    // Search spans years, so older days say which one.
    return date.year == now.year
        ? DateFormat.MMMEd().format(date)
        : DateFormat.yMMMEd().format(date);
  }

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<LedgerTransaction>>{};
    for (final t in transactions) {
      final day = DateTime(
        t.occurredAt.year,
        t.occurredAt.month,
        t.occurredAt.day,
      );
      (groups[day] ??= []).add(t);
    }
    final current = now ?? DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: day, value: items) in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Semantics(
              header: true,
              child: Text(
                dayLabel(day, current),
                style: context.textStyles.headline,
              ),
            ),
          ),
          GlassList(
            children: [
              for (final t in items)
                TransactionRow(
                  key: ValueKey(t.id),
                  transaction: t,
                  ledger: ledger,
                  onTap: () => onTap(t),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
