import 'package:flutter/material.dart';

/// Strict, consistent color palette for SAKI Mobile.
/// Every specific role (outer canvas, inner object fill, wireframe/text cyan,
/// user input white, press highlight) uses one fixed color across the entire app.
class SakiColors {
  SakiColors._();

  /// Outer near-black background (also used on splash screen).
  static const Color bgCanvas = Color(0xFF05080D);

  /// Uniform inner fill for all buttons, cards, inputs, and panels.
  static const Color bgSurface = Color(0xFF0A121C);

  /// Primary sky-blue / cyan for object outlines, icons, and UI labels.
  static const Color accentCyan = Color(0xFF00E5FF);

  /// Subtle neon glow around cyan outlines and splash text (not overexposed).
  static const Color glowCyan = Color(0x5900E5FF); // ~35% opacity

  /// Pure white text exclusively for user-typed input content.
  static const Color textInput = Color(0xFFFFFFFF);

  /// Highlight fill when pressing interactive objects (excluding text inputs).
  static const Color highlightFill = Color(0x4200E5FF); // ~26% opacity

  /// Highlight outline when pressing interactive objects.
  static const Color highlightBorder = Color(0xFF8CF4FF);

  /// Same-hue dimmed cyan for inactive alarms, placeholders, and dividers.
  static const Color cyanDim = Color(0x4700E5FF); // ~28% opacity
}

class SakiTypography {
  SakiTypography._();

  static const String primaryFont = 'Futura';
  static const List<String> fallbackFonts = <String>[
    'Microsoft YaHei',
    'PingFang SC',
    'Hiragino Sans',
    'Noto Sans CJK SC',
    'sans-serif',
  ];

  static const List<Shadow> subtleTextGlow = <Shadow>[
    Shadow(
      color: SakiColors.glowCyan,
      blurRadius: 6,
    ),
  ];

  static TextStyle uiText({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    double letterSpacing = 0.6,
    Color color = SakiColors.accentCyan,
    bool glow = true,
  }) {
    return TextStyle(
      fontFamily: primaryFont,
      fontFamilyFallback: fallbackFonts,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: color,
      shadows: glow ? subtleTextGlow : null,
    );
  }

  static TextStyle inputText({
    double fontSize = 15,
    double height = 1.45,
  }) {
    return TextStyle(
      fontFamily: primaryFont,
      fontFamilyFallback: fallbackFonts,
      fontSize: fontSize,
      height: height,
      color: SakiColors.textInput,
    );
  }
}

class SakiTheme {
  SakiTheme._();

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: SakiColors.bgCanvas,
      canvasColor: SakiColors.bgCanvas,
      fontFamily: SakiTypography.primaryFont,
      colorScheme: const ColorScheme.dark(
        surface: SakiColors.bgSurface,
        primary: SakiColors.accentCyan,
        onPrimary: SakiColors.bgCanvas,
        secondary: SakiColors.accentCyan,
        onSecondary: SakiColors.bgCanvas,
        onSurface: SakiColors.accentCyan,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: SakiColors.accentCyan,
        selectionColor: SakiColors.highlightFill,
        selectionHandleColor: SakiColors.accentCyan,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dialogTheme: const DialogThemeData(
        backgroundColor: SakiColors.bgSurface,
      ),
    );
  }
}
