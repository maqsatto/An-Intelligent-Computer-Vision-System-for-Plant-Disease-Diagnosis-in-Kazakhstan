import 'package:material_ui/material_ui.dart';

/// Port of the Expo design language: deep green, cream, soft shadows, 20px cards.
abstract final class AgroColors {
  static const background = Color(0xFFF5F8F2);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFEEF5EB);
  static const brand = Color(0xFF1B6B3A);
  static const brandDark = Color(0xFF104D29);
  static const tint = Color(0xFFE4F3E6);
  static const lime = Color(0xFFD9F5C2);
  static const text = Color(0xFF14241A);
  static const muted = Color(0xFF667568);
  static const border = Color(0xFFE0E9DE);
  static const warning = Color(0xFFFFF4DE);
  static const warningText = Color(0xFF8A5A00);
  static const danger = Color(0xFFB3261E);
  static const dangerTint = Color(0xFFFDECEA);
  static const blue = Color(0xFF2463EB);
}

const double kRadius = 20;
const double kCardRadius = 22;

ThemeData buildAgroTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: AgroColors.brand).copyWith(
      primary: AgroColors.brand,
      onPrimary: Colors.white,
      secondary: AgroColors.lime,
      surface: AgroColors.surface,
      error: AgroColors.danger,
    ),
  );
  final text = base.textTheme.apply(bodyColor: AgroColors.text, displayColor: AgroColors.text);

  return base.copyWith(
    scaffoldBackgroundColor: AgroColors.background,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: text.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
        color: AgroColors.muted,
      ),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.4),
      bodySmall: text.bodySmall?.copyWith(color: AgroColors.muted, height: 1.35),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AgroColors.text),
      titleTextStyle: TextStyle(
        color: AgroColors.text,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: AgroColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kCardRadius),
        side: const BorderSide(color: AgroColors.border),
      ),
      shadowColor: const Color(0x12102A1A),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AgroColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AgroColors.brandDark,
        backgroundColor: AgroColors.surfaceAlt,
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AgroColors.brand),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AgroColors.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AgroColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AgroColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AgroColors.brand, width: 1.6),
      ),
      labelStyle: const TextStyle(color: AgroColors.muted),
    ),
    dividerTheme: const DividerThemeData(color: AgroColors.border, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AgroColors.text,
    ),
  );
}
