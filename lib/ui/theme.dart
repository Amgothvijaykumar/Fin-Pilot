import 'package:flutter/material.dart';

const brandGreen = Color(0xFF1F4E3D);
const _mint = Color(0xFFCFE8D8);
const _orange = Color(0xFFCB7A2C);
const _peach = Color(0xFFFADCC6);

/// Android's own serif and fixed-width fonts, so none are added to the app.
const serif = 'serif';
const mono = 'monospace';

ThemeData appTheme(Brightness brightness) {
  final seeded = ColorScheme.fromSeed(seedColor: brandGreen, brightness: brightness);
  final scheme = brightness == Brightness.dark
      ? seeded.copyWith(
          secondary: const Color(0xFFE9A364),
          tertiaryContainer: const Color(0xFF5C3A1E),
          onTertiaryContainer: _peach)
      : seeded.copyWith(
          primary: brandGreen,
          onPrimary: Colors.white,
          secondary: _orange,
          secondaryContainer: _mint,
          onSecondaryContainer: brandGreen,
          tertiaryContainer: _peach,
          onTertiaryContainer: const Color(0xFF5B3413),
          surface: const Color(0xFFF8FAF5),
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: const Color(0xFFF1F4EE),
          surfaceContainerHighest: const Color(0xFFE9EDE6),
        );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  final button = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final text = ThemeData(brightness: brightness).textTheme;
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium
          ?.copyWith(fontFamily: serif, fontWeight: FontWeight.w700),
      headlineSmall:
          text.headlineSmall?.copyWith(fontFamily: serif, fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontFamily: serif,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface)),
    cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: rounded),
    chipTheme: ChipThemeData(
        showCheckmark: false,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        backgroundColor: scheme.surfaceContainerHigh,
        selectedColor: scheme.primary,
        labelStyle: text.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: WidgetStateColor.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? scheme.onPrimary
                    : scheme.onSurface))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant)),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: button)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), shape: button)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Colour for money received.
Color moneyIn(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF1B7F4B)
        : const Color(0xFF7FD8A4);

/// Amounts line up when every digit has the same width.
TextStyle? amountStyle(TextStyle? base) =>
    base?.copyWith(fontFamily: mono, fontWeight: FontWeight.w700);
