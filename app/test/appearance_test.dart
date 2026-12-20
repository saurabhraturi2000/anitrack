import 'package:anitrack/utils/appearance_provider.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Noir is the default style for a fresh install', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(appearanceProvider).style, AppStyle.noir);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appearanceProvider).style, AppStyle.noir);
  });

  test('a saved style choice is still honoured', () async {
    SharedPreferences.setMockInitialValues({
      'appearance.style': AppStyle.komori.index,
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(appearanceProvider);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appearanceProvider).style, AppStyle.komori);
  });

  test('Noir builds dark and light themes with its palette', () {
    for (final brightness in Brightness.values) {
      final theme = AppThemeFactory.buildTheme(
        style: AppStyle.noir,
        brightness: brightness,
        fontFamily: 'Poppins',
      );
      final palette = theme.extension<AppPalette>()!;
      expect(theme.scaffoldBackgroundColor, palette.background);
      expect(theme.colorScheme.primary, palette.accent);
    }
  });
}
