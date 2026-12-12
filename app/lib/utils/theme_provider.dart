import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';

class ThemeNotifier extends Notifier<int> {
  @override
  int build() {
    unawaited(_loadTheme());
    return 0;
  }

  ThemeData get currentTheme => AppThemes.themes[state];

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    state = prefs.getInt('themeIndex') ?? 0;
  }

  Future<void> changeTheme(int index) async {
    state = index;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('themeIndex', state);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, int>(ThemeNotifier.new);
