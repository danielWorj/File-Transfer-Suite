import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Couleurs de la charte SenIci (voir ui/designui.html).
class C {
  static const bg = Color(0xFFF4F5F7);
  static const surface = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFF8F9FB);
  static const border = Color(0xFFE2E5EA);
  static const borderStrong = Color(0xFFC9CED6);
  static const ink = Color(0xFF151B2C);
  static const ink2 = Color(0xFF3B4357);
  static const muted = Color(0xFF6B7385);
  static const navy = Color(0xFF14224F);
  static const primary = Color(0xFF2F5DD0);
  static const primarySoft = Color(0xFFEEF2FC);
  static const success = Color(0xFF1E8E5A);
  static const successSoft = Color(0xFFE8F5EE);
  static const danger = Color(0xFFC0392B);
  static const dangerSoft = Color(0xFFFBEDEB);
  static const dark = Color(0xFF0E121B);
}

const double kRadius = 6;
const double kRadiusSm = 4;

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.primary,
      primary: C.primary,
      surface: C.surface,
      onSurface: C.ink,
      error: C.danger,
    ),
    scaffoldBackgroundColor: C.bg,
    splashFactory: InkRipple.splashFactory,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: C.ink,
    displayColor: C.ink,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius));
  return base.copyWith(
    textTheme: text,
    appBarTheme: const AppBarTheme(
      backgroundColor: C.surface,
      foregroundColor: C.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: const DividerThemeData(color: C.border, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        shape: shape,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.ink,
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: C.borderStrong),
        shape: shape,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.ink2,
        minimumSize: const Size(0, 44),
        shape: shape,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: const BorderSide(color: C.borderStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: const BorderSide(color: C.borderStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: const BorderSide(color: C.primary, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.ink,
      shape: shape,
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: C.primary,
      linearTrackColor: C.border,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    ),
  );
}

/// Styles de texte récurrents.
class T {
  static const title = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: C.ink);
  static const h = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.ink);
  static const body = TextStyle(fontSize: 14, color: C.ink);
  static const name = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: C.ink);
  static const sub = TextStyle(fontSize: 12, color: C.muted);
  static const label = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: C.muted);
  static const mono = TextStyle(fontSize: 12, fontFamily: 'monospace', color: C.muted);
}
