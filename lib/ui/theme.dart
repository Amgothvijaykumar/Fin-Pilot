import 'package:flutter/material.dart';

const brandDark = Color(0xFF12355B);
const brandLight = Color(0xFF1F6F8B);

ThemeData appTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
      seedColor: brandLight, primary: brightness == Brightness.light ? brandDark : null,
      brightness: brightness);
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface, scrolledUnderElevation: 0, centerTitle: false),
    cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: rounded),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 52))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Colour for money received.
Color moneyIn(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF1B7F4B)
        : const Color(0xFF7FD8A4);
