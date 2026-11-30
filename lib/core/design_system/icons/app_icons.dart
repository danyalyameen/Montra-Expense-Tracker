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
  static const IconData transactions = LucideIcons.arrowLeftRight;
  static const IconData transactionsSelected = LucideIcons600.arrowLeftRight;
  static const IconData budgets = LucideIcons.chartPie;
  static const IconData budgetsSelected = LucideIcons600.chartPie;
  static const IconData plan = LucideIcons.target;
  static const IconData planSelected = LucideIcons600.target;
  static const IconData profile = LucideIcons.circleUser;
  static const IconData profileSelected = LucideIcons600.circleUser;
  static const IconData settings = LucideIcons.settings;
  static const IconData settingsSelected = LucideIcons600.settings;

  // Money movement
  static const IconData income = LucideIcons600.arrowDownLeft;
  static const IconData expense = LucideIcons600.arrowUpRight;
  static const IconData transfer = LucideIcons600.arrowLeftRight;
  static const IconData swap = LucideIcons.arrowDownUp;

  // Wallets
  static const IconData cash = LucideIcons.wallet;
  static const IconData bank = LucideIcons.landmark;
  static const IconData card = LucideIcons.creditCard;

  // Navigation chrome
  static const IconData back = LucideIcons.chevronLeft;
  static const IconData forward = LucideIcons.chevronRight;
  static const IconData dropdown = LucideIcons.chevronDown;
  static const IconData close = LucideIcons.x;
  static const IconData filter = LucideIcons.slidersHorizontal;
  static const IconData delete = LucideIcons.trash2;
  static const IconData user = LucideIcons.user;
  static const IconData info = LucideIcons.info;

  /// Icon for a category's `iconKey`.
  static IconData category(String key) => switch (key) {
    'food' => LucideIcons.utensils,
    'shopping' => LucideIcons.shoppingBag,
    'transport' => LucideIcons.car,
    'bills' => LucideIcons.zap,
    'subscriptions' => LucideIcons.repeat,
    'health' => LucideIcons.heartPulse,
    'entertainment' => LucideIcons.clapperboard,
    'education' => LucideIcons.graduationCap,
    'travel' => LucideIcons.plane,
    'salary' => LucideIcons.briefcase,
    'business' => LucideIcons.store,
    'freelance' => LucideIcons.laptop,
    'gifts' => LucideIcons.gift,
    'investments' => LucideIcons.trendingUp,
    'home' => LucideIcons.house,
    'rent' => LucideIcons.building2,
    'groceries' => LucideIcons.shoppingCart,
    'coffee' => LucideIcons.coffee,
    'clothes' => LucideIcons.shirt,
    'phone' => LucideIcons.smartphone,
    'internet' => LucideIcons.wifi,
    'fuel' => LucideIcons.fuel,
    'bus' => LucideIcons.bus,
    'medicine' => LucideIcons.pill,
    'doctor' => LucideIcons.stethoscope,
    'fitness' => LucideIcons.dumbbell,
    'beauty' => LucideIcons.scissors,
    'kids' => LucideIcons.baby,
    'pets' => LucideIcons.pawPrint,
    'books' => LucideIcons.book,
    'games' => LucideIcons.gamepad2,
    'music' => LucideIcons.music,
    'repairs' => LucideIcons.wrench,
    'charity' => LucideIcons.handCoins,
    'savings' => LucideIcons.piggyBank,
    'tax' => LucideIcons.landmark,
    'cash' => LucideIcons.banknote,
    'rewards' => LucideIcons.trophy,
    _ => LucideIcons.circleEllipsis,
  };

  /// Icons offered for a new or edited category.
  static const List<String> categoryKeys = [
    'food',
    'groceries',
    'coffee',
    'shopping',
    'clothes',
    'home',
    'rent',
    'bills',
    'internet',
    'phone',
    'subscriptions',
    'transport',
    'fuel',
    'bus',
    'travel',
    'health',
    'medicine',
    'doctor',
    'fitness',
    'beauty',
    'kids',
    'pets',
    'education',
    'books',
    'entertainment',
    'games',
    'music',
    'repairs',
    'gifts',
    'charity',
    'tax',
    'salary',
    'business',
    'freelance',
    'investments',
    'savings',
    'cash',
    'rewards',
    'other',
  ];

  // Content
  static const IconData wallet = LucideIcons.wallet;
  static const IconData pro = LucideIcons.crown;
  static const IconData currency = LucideIcons.coins;
  static const IconData showAmounts = LucideIcons.eye;
  static const IconData hideAmounts = LucideIcons.eyeOff;
  static const IconData celebrate = LucideIcons.partyPopper;
  static const IconData gallery = LucideIcons.sparkles;
  static const IconData appearance = LucideIcons.sunMoon;

  // Planning
  static const IconData goal = LucideIcons.piggyBank;
  static const IconData debt = LucideIcons.handCoins;
  static const IconData recurring = LucideIcons.calendarClock;
  static const IconData calendar = LucideIcons.calendarDays;
  static const IconData skip = LucideIcons.skipForward;
  static const IconData paid = LucideIcons.circleCheck;
  static const IconData report = LucideIcons.chartBar;
  static const IconData trend = LucideIcons.chartLine;

  // Controls
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData check = LucideIcons.check;
  static const IconData search = LucideIcons.search;
  static const IconData searchEmpty = LucideIcons.searchX;
  static const IconData clear = LucideIcons.x;
  static const IconData edit = LucideIcons.pencil;
  static const IconData export = LucideIcons.fileSpreadsheet;
  static const IconData reminder = LucideIcons.bellRing;
  static const IconData trial = LucideIcons.hourglass;
  static const IconData cancel = LucideIcons.ban;
  static const IconData resume = LucideIcons.rotateCcw;
  static const IconData priceUp = LucideIcons.trendingUp;
  static const IconData priceDown = LucideIcons.trendingDown;
  static const IconData savings = LucideIcons.piggyBank;
  static const IconData duplicate = LucideIcons.copy;
  static const IconData calculator = LucideIcons.calculator;
  static const IconData attachment = LucideIcons.paperclip;
  static const IconData camera = LucideIcons.camera;
  static const IconData gallery2 = LucideIcons.image;
  static const IconData lock = LucideIcons.lockKeyhole;
  static const IconData privacy = LucideIcons.shieldCheck;
  static const IconData biometric = LucideIcons.fingerprint;
  static const IconData backup = LucideIcons.databaseBackup;
  static const IconData restore = LucideIcons.archiveRestore;
  static const IconData palette = LucideIcons.palette;
  static const IconData tag = LucideIcons.tag;
  static const IconData unselected = LucideIcons.circle;
  static const IconData cloud = LucideIcons.cloud;
  static const IconData cloudOff = LucideIcons.cloudOff;
  static const IconData sync = LucideIcons.refreshCw;
  static const IconData mail = LucideIcons.mail;
  static const IconData signOut = LucideIcons.logOut;
  static const IconData add = LucideIcons.plus;
  static const IconData star = LucideIcons.star;
  static const IconData friends = LucideIcons.users;
  static const IconData friendsSelected = LucideIcons600.users;
  static const IconData scan = LucideIcons.scanLine;
  static const IconData link = LucideIcons.link;
  static const IconData subtract = LucideIcons.minus;
}
