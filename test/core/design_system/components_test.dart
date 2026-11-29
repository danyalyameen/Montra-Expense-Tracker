import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/components/rolling_number_text.dart';
import 'package:expense_tracker/core/design_system/components/skeleton.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('AmountText', () {
    const amount = Money(123450, Currency.usd);

    testWidgets('shows the formatted amount to screen readers', (tester) async {
      await tester.pumpComponent(const AmountText(amount));
      expect(find.bySemanticsLabel(amount.format()), findsOneWidget);
    });

    testWidgets('masks the amount in privacy mode', (tester) async {
      final privacy = PrivacyModeCubit()..set(hidden: true);
      await tester.pumpComponent(const AmountText(amount), privacy: privacy);

      expect(find.text(AmountText.mask), findsOneWidget);
      expect(find.bySemanticsLabel('Amount hidden'), findsOneWidget);
      expect(find.bySemanticsLabel(amount.format()), findsNothing);
    });

    testWidgets('huge amounts shrink to fit instead of overflowing', (
      tester,
    ) async {
      for (final reduceMotion in [false, true]) {
        await tester.pumpComponent(
          const SizedBox(
            width: 120,
            child: AmountText(Money(999999999999999, Currency.usd)),
          ),
          reduceMotion: reduceMotion,
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('adds a plus sign to positive amounts when asked', (
      tester,
    ) async {
      await tester.pumpComponent(
        const AmountText(amount, showPlusSign: true),
        reduceMotion: true,
      );
      expect(find.text('+${amount.format()}'), findsOneWidget);
    });
  });

  group('RollingNumberText', () {
    testWidgets('renders plain text when motion is reduced', (tester) async {
      await tester.pumpComponent(
        const RollingNumberText('\$12.50', style: TextStyle()),
        reduceMotion: true,
      );
      expect(find.text('\$12.50'), findsOneWidget);
    });

    testWidgets('settles on the new value after rolling', (tester) async {
      Widget build(String text, int value) =>
          RollingNumberText(text, style: const TextStyle(), value: value);

      await tester.pumpComponent(build('\$10.00', 1000));
      await tester.pumpComponent(build('\$12.50', 1250));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('\$12.50'), findsOneWidget);
      // Only the new characters remain once the animation is done.
      expect(find.text('0'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    });
  });

  group('PressableScale', () {
    testWidgets('calls onPressed and gives haptic feedback', (tester) async {
      final haptics = <String?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String?);
          }
          return null;
        },
      );
      var presses = 0;
      await tester.pumpComponent(
        PressableScale(onPressed: () => presses++, child: const Text('Tap')),
      );

      await tester.tap(find.text('Tap'));
      await tester.pumpAndSettle();

      expect(presses, 1);
      expect(haptics, ['HapticFeedbackType.selectionClick']);
    });

    testWidgets('does nothing when disabled', (tester) async {
      await tester.pumpComponent(
        const PressableScale(onPressed: null, child: Text('Tap')),
      );
      await tester.tap(find.text('Tap'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Skeleton', () {
    testWidgets('announces loading and stays still with reduced motion', (
      tester,
    ) async {
      await tester.pumpComponent(
        const Skeleton(child: SkeletonListTile()),
        reduceMotion: true,
      );
      // Would time out if the shimmer kept animating.
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('shimmers when motion is allowed', (tester) async {
      await tester.pumpComponent(const Skeleton(child: SkeletonListTile()));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ShaderMask), findsOneWidget);
    });
  });

  group('Celebration', () {
    testWidgets('shows confetti, then removes it', (tester) async {
      await tester.pumpComponent(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Celebration.show(context),
            child: const Text('Party'),
          ),
        ),
      );

      await tester.tap(find.text('Party'));
      await tester.pump();
      expect(find.byType(ConfettiBurst), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byType(ConfettiBurst), findsNothing);
    });

    testWidgets('skips confetti but keeps the haptic with reduced motion', (
      tester,
    ) async {
      final haptics = <String?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String?);
          }
          return null;
        },
      );
      await tester.pumpComponent(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Celebration.show(context),
            child: const Text('Party'),
          ),
        ),
        reduceMotion: true,
      );

      await tester.tap(find.text('Party'));
      await tester.pump();

      expect(find.byType(ConfettiBurst), findsNothing);
      expect(haptics, contains('HapticFeedbackType.successNotification'));
    });
  });
}
