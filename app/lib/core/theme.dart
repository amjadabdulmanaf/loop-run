import 'package:flutter/material.dart';

/// "Night run" palette: near-black canvas, neon lime accent.
class AppColors {
  static const bg = Color(0xFF0A0C10);
  static const surface = Color(0xFF14171F);
  static const surfaceHigh = Color(0xFF1D212B);
  static const border = Color(0x1FFFFFFF);
  static const lime = Color(0xFFC6FF3D);
  static const mint = Color(0xFF5CF2A0);
  static const coral = Color(0xFFFF6B4A);
  static const cyan = Color(0xFF3DD9FF);
  static const violet = Color(0xFFB98CFF);
  static const textPrimary = Color(0xFFF4F6FA);
  static const textSecondary = Color(0xFF9AA3B2);

  static const routeColors = [lime, coral, cyan, violet, Color(0xFFFFC94A)];

  static const accentGradient = LinearGradient(
    colors: [lime, mint],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

class AppText {
  // Fonts are bundled in assets/fonts and declared in pubspec.yaml.
  static const String interFamily = 'Inter';
  static const String displayFamily = 'SpaceGrotesk';

  static const TextStyle _display =
      TextStyle(fontFamily: displayFamily, height: 1.0, letterSpacing: -0.5);
  static const TextStyle _label = TextStyle(
      fontFamily: interFamily,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.4);
  static const TextStyle _body =
      TextStyle(fontFamily: interFamily, fontWeight: FontWeight.w500);

  /// Big numbers & headings.
  static TextStyle display(double size,
          {Color color = AppColors.textPrimary,
          FontWeight weight = FontWeight.w700}) =>
      _display.copyWith(fontSize: size, fontWeight: weight, color: color);

  /// Small caps-style labels ("LOOP 1", "EST. TIME").
  static TextStyle label({Color color = AppColors.textSecondary}) =>
      _label.copyWith(color: color);

  static TextStyle body(
          {Color color = AppColors.textPrimary, double size = 14}) =>
      _body.copyWith(fontSize: size, color: color);
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.lime,
      onPrimary: Colors.black,
      secondary: AppColors.coral,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.coral,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
        fontFamily: AppText.interFamily,
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: const TextStyle(
          fontFamily: AppText.interFamily, color: AppColors.textPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: AppColors.lime,
      inactiveTrackColor: AppColors.surfaceHigh,
      thumbColor: Colors.white,
      overlayColor: AppColors.lime.withValues(alpha: 0.15),
      thumbShape:
          const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 6),
      tickMarkShape: SliderTickMarkShape.noTickMark,
      showValueIndicator: ShowValueIndicator.never,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
  );
}
