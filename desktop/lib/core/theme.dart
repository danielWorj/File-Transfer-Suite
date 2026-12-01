import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Couleurs de la charte SenIci (voir ui/designui.html).
class C {
  static const bg = Color(0xFFF4F5F7);
  static const surface = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFF8F9FB);
  static const hover = Color(0xFFEEF0F3);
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
}

const double kRadius = 6;
const double kRadiusSm = 4;

class T {
  static const page = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: C.ink);
  static const h = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.ink);
  static const body = TextStyle(fontSize: 13.5, color: C.ink);
  static const name = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: C.ink);
  static const sub = TextStyle(fontSize: 12, color: C.muted);
  static const label = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: C.muted);
  static const mono = TextStyle(fontSize: 12, fontFamily: 'Consolas', color: C.ink2);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: C.primary, primary: C.primary, surface: C.surface, onSurface: C.ink),
    scaffoldBackgroundColor: C.bg,
    visualDensity: VisualDensity.standard,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: C.ink, displayColor: C.ink);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius));
  const btnText = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  return base.copyWith(
    textTheme: text,
    dividerTheme: const DividerThemeData(color: C.border, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: shape,
        textStyle: btnText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.ink,
        backgroundColor: C.surface,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: const BorderSide(color: C.borderStrong),
        shape: shape,
        textStyle: btnText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: C.ink2, shape: shape, textStyle: btnText),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: C.ink2,
        shape: shape,
        minimumSize: const Size(32, 32),
        padding: const EdgeInsets.all(6),
        iconSize: 18,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: const TextStyle(color: C.muted, fontSize: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: C.borderStrong)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: C.borderStrong)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: const BorderSide(color: C.primary, width: 1.5)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(kRadiusSm)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.ink,
      width: 440,
      shape: shape,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.primary, linearTrackColor: C.border),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      side: const BorderSide(color: C.borderStrong, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.primary : C.surface),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
