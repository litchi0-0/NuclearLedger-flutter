import 'package:flutter/material.dart';

const ledgerPaper = Color(0xfff8efe1);
const ledgerSheet = Color(0xfffffaf1);
const ledgerInk = Color(0xff39281f);
const ledgerMuted = Color(0xff705746);
const ledgerRule = Color(0xffddc8ad);
const ledgerHoney = Color(0xfff1d09b);
const ledgerGreen = Color(0xff28554b);
const ledgerRust = Color(0xff984520);

ThemeData walnutLedgerTheme() {
  final colors =
      ColorScheme.fromSeed(
        seedColor: ledgerGreen,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      ).copyWith(
        primary: ledgerGreen,
        onPrimary: ledgerSheet,
        primaryContainer: const Color(0xffdce8d8),
        onPrimaryContainer: const Color(0xff234538),
        secondaryContainer: ledgerHoney,
        onSecondaryContainer: ledgerInk,
        surface: ledgerSheet,
        onSurface: ledgerInk,
        onSurfaceVariant: ledgerMuted,
        outline: const Color(0xffa78667),
        outlineVariant: ledgerRule,
      );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'FusionPixel',
    fontFamilyFallback: const ['.AppleSystemUIFont', 'Roboto'],
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: ledgerRule),
  );
  return base.copyWith(
    scaffoldBackgroundColor: ledgerPaper,
    appBarTheme: const AppBarTheme(
      backgroundColor: ledgerPaper,
      foregroundColor: ledgerInk,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: ledgerSheet,
      surfaceTintColor: Colors.transparent,
      indicatorColor: ledgerHoney,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: ledgerGreen,
      foregroundColor: ledgerSheet,
      elevation: 2,
    ),
    dividerColor: ledgerRule,
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: ledgerSheet,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: ledgerGreen, width: 2),
      ),
    ),
  );
}
