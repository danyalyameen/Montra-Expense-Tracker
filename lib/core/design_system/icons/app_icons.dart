import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

/// Every icon the app uses, by meaning rather than by glyph name.
///
/// Screens import only this file, so the icon set can be swapped in one
/// place. Icons come from Lucide (MIT license).
abstract final class AppIcons {
  // Navigation (the "selected" variants use a heavier stroke).
  static const IconData home = LucideIcons.house;
  static const IconData homeSelected = LucideIcons600.house;
  static const IconData transactions = LucideIcons.receipt;
  static const IconData transactionsSelected = LucideIcons600.receipt;
  static const IconData budgets = LucideIcons.chartPie;
  static const IconData budgetsSelected = LucideIcons600.chartPie;
  static const IconData settings = LucideIcons.settings;
  static const IconData settingsSelected = LucideIcons600.settings;

  // Content
  static const IconData wallet = LucideIcons.wallet;
  static const IconData pro = LucideIcons.crown;
  static const IconData currency = LucideIcons.coins;
  static const IconData showAmounts = LucideIcons.eye;
  static const IconData hideAmounts = LucideIcons.eyeOff;
  static const IconData celebrate = LucideIcons.partyPopper;
  static const IconData gallery = LucideIcons.sparkles;

  // Controls
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData check = LucideIcons.check;
  static const IconData search = LucideIcons.search;
  static const IconData add = LucideIcons.plus;
  static const IconData subtract = LucideIcons.minus;
}
