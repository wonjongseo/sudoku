import 'package:flutter/material.dart';

class AppThemes {
  static ThemeData get light => _make(Brightness.light);
  static ThemeData get dark => _make(Brightness.dark);
  static ThemeData _make(Brightness brightness) {
    const accent = Color(0xff0f806e);
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: dark ? const Color(0xff11151b) : const Color(0xfff5f7fa),
      onSurface: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
      primary: dark ? const Color(0xff7ce1c6) : const Color(0xff0e6959),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xff101319)
          : const Color(0xfff5f7fa),
      dividerColor: dark ? const Color(0xff38414d) : const Color(0xffd6dce3),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textTheme: Typography.material2021().white.apply(
        bodyColor: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
        displayColor: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
      ),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xff1b2029) : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
