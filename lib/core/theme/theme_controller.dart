import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/preferences_service.dart';
import 'app_theme.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    switch (ref.read(preferencesServiceProvider).themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(preferencesServiceProvider).setThemeMode(mode.name);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class AccentColorNotifier extends Notifier<Color> {
  @override
  Color build() {
    final saved = ref.read(preferencesServiceProvider).accentColor;
    return saved == null ? AppTheme.defaultAccent : Color(saved);
  }

  Future<void> set(Color color) async {
    state = color;
    await ref.read(preferencesServiceProvider).setAccentColor(color.toARGB32());
  }
}

class TextScaleNotifier extends Notifier<double> {
  @override
  double build() => ref.read(preferencesServiceProvider).textScale;

  Future<void> set(double v) async {
    state = v;
    await ref.read(preferencesServiceProvider).setTextScale(v);
  }
}

final textScaleProvider =
    NotifierProvider<TextScaleNotifier, double>(TextScaleNotifier.new);

final accentColorProvider =
    NotifierProvider<AccentColorNotifier, Color>(AccentColorNotifier.new);
