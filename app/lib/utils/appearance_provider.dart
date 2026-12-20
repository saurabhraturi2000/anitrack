import 'dart:async';

import 'package:anitrack/utils/appearance_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppearanceState {
  const AppearanceState({
    required this.style,
    required this.themeMode,
    required this.fontScale,
  });

  final AppStyle style;
  final ThemeMode themeMode;
  final double fontScale;

  AppearanceState copyWith({
    AppStyle? style,
    ThemeMode? themeMode,
    double? fontScale,
  }) {
    return AppearanceState(
      style: style ?? this.style,
      themeMode: themeMode ?? this.themeMode,
      fontScale: fontScale ?? this.fontScale,
    );
  }
}

class AppearanceNotifier extends Notifier<AppearanceState> {
  static const _styleKey = 'appearance.style';
  static const _modeKey = 'appearance.mode';
  static const _fontScaleKey = 'appearance.fontScale';
  static const defaultStyle = AppStyle.noir;

  Timer? _fontScalePersistTimer;

  @override
  AppearanceState build() {
    ref.onDispose(() {
      _fontScalePersistTimer?.cancel();
    });
    unawaited(_load());
    return const AppearanceState(
      style: defaultStyle,
      themeMode: ThemeMode.dark,
      fontScale: 1,
    );
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    final styleIndex = prefs.getInt(_styleKey) ?? defaultStyle.index;
    final modeIndex = prefs.getInt(_modeKey) ?? ThemeMode.dark.index;
    final fontScale = prefs.getDouble(_fontScaleKey) ?? 1;

    state = AppearanceState(
      style: AppStyle.values[styleIndex.clamp(0, AppStyle.values.length - 1)],
      themeMode:
          ThemeMode.values[modeIndex.clamp(0, ThemeMode.values.length - 1)],
      fontScale: fontScale.clamp(0.8, 1.4),
    );
  }

  Future<void> setStyle(AppStyle style) async {
    if (state.style == style) return;
    state = state.copyWith(style: style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_styleKey, style.index);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) return;
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_modeKey, mode.index);
  }

  void setFontScale(double scale) {
    final normalized = scale.clamp(0.8, 1.4);
    if (state.fontScale == normalized) return;
    state = state.copyWith(fontScale: normalized);
    _fontScalePersistTimer?.cancel();
    _fontScalePersistTimer = Timer(const Duration(milliseconds: 250), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fontScaleKey, normalized);
    });
  }
}

final appearanceProvider =
    NotifierProvider<AppearanceNotifier, AppearanceState>(
  AppearanceNotifier.new,
);
