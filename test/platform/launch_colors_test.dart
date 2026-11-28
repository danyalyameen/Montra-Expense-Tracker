import 'dart:io';

import 'package:expense_tracker/core/design_system/tokens/app_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Android launch screen must use the same background as the app, or
/// users see a flash of a different color while the app starts.
void main() {
  Color readAndroidColor(String valuesDir) {
    final xml = File('android/app/src/main/res/$valuesDir/colors.xml')
        .readAsStringSync();
    final hex = RegExp(
      r'<color name="app_background">#([0-9A-Fa-f]{6})</color>',
    ).firstMatch(xml)!.group(1)!;
    return Color(int.parse('FF$hex', radix: 16));
  }

  test('light launch background matches the app background', () {
    expect(readAndroidColor('values'), AppColors.light.background);
  });

  test('dark launch background matches the app background', () {
    expect(readAndroidColor('values-night'), AppColors.dark.background);
  });
}
