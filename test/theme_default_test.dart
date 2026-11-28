import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default accent is black on light and white on dark', () {
    const prefs = ThemePrefsState();
    expect(AppTheme.light(prefs, null).colorScheme.primary, Colors.black);
    expect(AppTheme.dark(prefs, null).colorScheme.primary, Colors.white);
  });

  test('legacy orange starter palette migrates to the new default', () {
    final prefs = ThemePrefsState.fromMap({
      'primaryColor': 0xFFFF7A1A,
      'secondaryColor': 0xFFFFA25C,
      'tertiaryColor': 0xFFE85D04,
    });
    expect(prefs.primaryColor, isNull);
    expect(AppTheme.dark(prefs, null).colorScheme.primary, Colors.white);
  });
}
