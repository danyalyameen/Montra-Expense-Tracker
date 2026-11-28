import 'package:expense_tracker/core/responsive/window_size.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps widths to Material window size classes', () {
    expect(WindowSize.fromWidth(360), WindowSize.compact);
    expect(WindowSize.fromWidth(599.9), WindowSize.compact);
    expect(WindowSize.fromWidth(600), WindowSize.medium);
    expect(WindowSize.fromWidth(839), WindowSize.medium);
    expect(WindowSize.fromWidth(840), WindowSize.expanded);
    expect(WindowSize.fromWidth(1199), WindowSize.expanded);
    expect(WindowSize.fromWidth(1200), WindowSize.large);
  });

  test('isAtLeast compares by size order', () {
    expect(WindowSize.expanded.isAtLeast(WindowSize.medium), isTrue);
    expect(WindowSize.compact.isAtLeast(WindowSize.medium), isFalse);
    expect(WindowSize.medium.isAtLeast(WindowSize.medium), isTrue);
  });

  testWidgets('adaptive falls back to the nearest smaller value', (
    tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1300, 900)),
        child: Builder(
          builder: (context) {
            picked = context.adaptive(compact: 'phone', medium: 'tablet');
            return const SizedBox();
          },
        ),
      ),
    );
    expect(picked, 'tablet');
  });
}
