import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/tokens/app_colors.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter/widgets.dart';

/// Visual language for ledger concepts, shared by every screen so income is
/// always green with the same icon, expenses always red, transfers blue.
extension TransactionTypeUi on TransactionType {
  String get label => switch (this) {
    TransactionType.income => 'Income',
    TransactionType.expense => 'Expense',
    TransactionType.transfer => 'Transfer',
  };

  IconData get icon => switch (this) {
    TransactionType.income => AppIcons.income,
    TransactionType.expense => AppIcons.expense,
    TransactionType.transfer => AppIcons.transfer,
  };

  Color color(AppColors colors) => switch (this) {
    TransactionType.income => colors.income,
    TransactionType.expense => colors.expense,
    TransactionType.transfer => colors.transfer,
  };

  /// Rich gradient for colored headers and the add screens. Uses the vivid
  /// dark-mode tones so white text stays readable in both themes.
  List<Color> get headerGradient => switch (this) {
    TransactionType.income => const [Color(0xFF22B573), Color(0xFF0E7A4C)],
    TransactionType.expense => const [Color(0xFFFF5B61), Color(0xFFC4262E)],
    TransactionType.transfer => const [Color(0xFF4C8DFF), Color(0xFF1E4FD1)],
  };
}

extension CategoryUi on Category {
  /// The color to draw this category in: the user's own, or the preset.
  Color get tint => argb != null ? Color(argb!) : color.value;
}

extension CategoryColorUi on CategoryColor {
  /// Mid-tone colors that read well on both light and dark glass.
  Color get value => switch (this) {
    CategoryColor.amber => const Color(0xFFF59E0B),
    CategoryColor.rose => const Color(0xFFF43F5E),
    CategoryColor.sky => const Color(0xFF0EA5E9),
    CategoryColor.violet => const Color(0xFF8B5CF6),
    CategoryColor.indigo => const Color(0xFF6366F1),
    CategoryColor.coral => const Color(0xFFFB7185),
    CategoryColor.pink => const Color(0xFFEC4899),
    CategoryColor.teal => const Color(0xFF14B8A6),
    CategoryColor.cyan => const Color(0xFF06B6D4),
    CategoryColor.green => const Color(0xFF22C55E),
    CategoryColor.slate => const Color(0xFF64748B),
  };
}

extension WalletTypeUi on WalletType {
  String get label => switch (this) {
    WalletType.cash => 'Cash',
    WalletType.bank => 'Bank',
    WalletType.card => 'Card',
  };

  IconData get icon => switch (this) {
    WalletType.cash => AppIcons.cash,
    WalletType.bank => AppIcons.bank,
    WalletType.card => AppIcons.card,
  };
}
