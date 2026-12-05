import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:emergency_response_app/core/theme/theme_controller.dart';

void main() {
  test('ThemeController persists Light, Dark, and System modes across restarts', () async {
    SharedPreferences.setMockInitialValues({});
    final ctrl1 = ThemeController();
    await ctrl1.load();
    expect(ctrl1.mode, ThemeMode.system);

    await ctrl1.setMode(ThemeMode.dark);
    expect(ctrl1.mode, ThemeMode.dark);

    // Simulate app restart with a fresh controller instance
    final ctrl2 = ThemeController();
    await ctrl2.load();
    expect(ctrl2.mode, ThemeMode.dark);

    await ctrl2.setMode(ThemeMode.light);
    final ctrl3 = ThemeController();
    await ctrl3.load();
    expect(ctrl3.mode, ThemeMode.light);
  });
}
