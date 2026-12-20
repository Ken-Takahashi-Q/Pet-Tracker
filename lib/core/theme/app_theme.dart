import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Warm, calm glassmorphism color tokens matching the .dc.html screen designs.
abstract final class AppColors {
  // Background gradient stops (160 deg)
  static const Color bgTop = Color(0xFFEEF2EC);
  static const Color bgMid = Color(0xFFFAF7F2);
  static const Color bgBottom = Color(0xFFF6ECE4);

  // Ambient soft blobs
  static const Color blobSage = Color(0xFFBFD8C8);
  static const Color blobPeach = Color(0xFFF3C6B0);

  // Dark mode surfaces
  static const Color darkBackground = Color(0xFF171614);
  static const Color darkSurface = Color(0xFF211F1C);
  static const Color darkSurfaceVariant = Color(0xFF2C2925);

  // Ink & subtext
  static const Color ink = Color(0xFF2A2623);
  static const Color subtext = Color(0xFF6E625A);
  static const Color navInk = Color(0xFF5E544C);

  // Primary peach / coral CTA & accents
  static const Color peach = Color(0xFFF4A582);
  static const Color ctaStart = Color(0xFFF8C9AE);
  static const Color ctaEnd = Color(0xFFF08C66);
  static const Color butter = Color(0xFFF3E2A0);
  static const Color secondary = Color(0xFF5A7D6C);
  static const Color overdue = Color(0xFFB83B3B);

  // Soft pastel pet sex accents
  static const Color sexMale = Color(0xFF7BAFD4);
  static const Color sexFemale = Color(0xFFE394B4);

  // Pastel event tiles (AddEvent sheet)
  static const Color tileVetVisit = Color(0xFFF5D3B8);
  static const Color tileVaccine = Color(0xFFF5C2B5);
  static const Color tileMedication = Color(0xFFE8CDE0);
  static const Color tileWeight = Color(0xFFF6E8B4);
  static const Color tileExpense = Color(0xFFCFE3D6);
  static const Color tileMilestone = Color(0xFFBFD8E8);
  static const Color tilePhoto = Color(0xFFE6E1F0);
  static const Color tileMore = Color(0xFFEFE9E0);

  /// Distinct, accessible colors auto-assigned per pet for avatars,
  /// timeline dots, and chart lines.
  static const List<Color> petPalette = <Color>[
    Color(0xFFF08C66), // Warm coral
    Color(0xFF5A7D6C), // Sage
    Color(0xFF4A6FA5), // Slate blue
    Color(0xFFC98A2C), // Ochre
    Color(0xFF8C5E8A), // Plum
    Color(0xFF3E8A8A), // Teal
    Color(0xFFA8576C), // Dusty rose
    Color(0xFF6B7D4B), // Olive
  ];

  static Color petColorAt(int index) {
    return petPalette[index % petPalette.length];
  }
}

/// Material 3 light & dark themes with Fredoka/Nunito (EN) and NotoSansThai (TH).
abstract final class AppTheme {
  static bool _isThai = false;

  /// Use the platform's native system font on iOS.
  static bool get _useSystemFont =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static TextStyle headingStyle({
    double fontSize = 22,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    if (_useSystemFont) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );
    }

    final thaiFamily = GoogleFonts.notoSansThai().fontFamily;
    final fredokaFamily = GoogleFonts.fredoka().fontFamily;
    if (_isThai) {
      return GoogleFonts.notoSansThai(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ).copyWith(fontFamilyFallback: [?fredokaFamily]);
    }
    return GoogleFonts.fredoka(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
    ).copyWith(fontFamilyFallback: [?thaiFamily]);
  }

  static ThemeData get light => lightTheme();
  static ThemeData get dark => darkTheme();

  static ThemeData lightTheme({bool isThai = false}) {
    _isThai = isThai;
    final base = ThemeData.light(useMaterial3: true);
    final textTheme = _applyFonts(
      base.textTheme,
      AppColors.ink,
      isThai: isThai,
    );
    return _buildTheme(
      brightness: Brightness.light,
      isThai: isThai,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.ctaEnd,
        brightness: Brightness.light,
        primary: AppColors.ctaEnd,
        onPrimary: AppColors.ink,
        secondary: AppColors.secondary,
        error: AppColors.overdue,
        surface: Colors.white,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.subtext,
        surfaceContainerLowest: AppColors.bgMid,
        surfaceContainerHighest: AppColors.tileMore,
      ),
      scaffoldBackground: Colors.transparent,
      textTheme: textTheme,
    );
  }

  static ThemeData darkTheme({bool isThai = false}) {
    _isThai = isThai;
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = _applyFonts(
      base.textTheme,
      const Color(0xFFF5EFE8),
      isThai: isThai,
    );
    return _buildTheme(
      brightness: Brightness.dark,
      isThai: isThai,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.peach,
        brightness: Brightness.dark,
        primary: AppColors.peach,
        secondary: AppColors.secondary,
        surface: AppColors.darkSurface,
        surfaceContainerLowest: AppColors.darkBackground,
        surfaceContainerHighest: AppColors.darkSurfaceVariant,
      ),
      scaffoldBackground: AppColors.darkBackground,
      textTheme: textTheme,
    );
  }

  static TextTheme _applyFonts(
    TextTheme base,
    Color defaultColor, {
    required bool isThai,
  }) {
    final colored = base.apply(
      bodyColor: defaultColor,
      displayColor: defaultColor,
    );
    if (_useSystemFont) {
      // SF system fonts have different glyph metrics from the bundled display
      // fonts. A slightly smaller size and explicit line height prevent
      // DisplayLarge from overflowing tight headers on iPhone layouts.
      return colored.copyWith(
        displayLarge: colored.displayLarge?.copyWith(
          fontSize: 48,
          height: 1.1,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      );
    }

    final thaiFamily = GoogleFonts.notoSansThai().fontFamily;
    final fredokaFamily = GoogleFonts.fredoka().fontFamily;
    final nunitoFamily = GoogleFonts.nunito().fontFamily;

    TextStyle withFallback(TextStyle style, String? fallback) {
      if (fallback == null) return style;
      return style.copyWith(fontFamilyFallback: [fallback]);
    }

    if (isThai) {
      return colored.copyWith(
        displayLarge: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.displayLarge),
          fredokaFamily,
        ),
        displayMedium: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.displayMedium),
          fredokaFamily,
        ),
        displaySmall: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.displaySmall),
          fredokaFamily,
        ),
        headlineLarge: withFallback(
          GoogleFonts.notoSansThai(
            textStyle: colored.headlineLarge,
            fontWeight: FontWeight.w600,
          ),
          fredokaFamily,
        ),
        headlineMedium: withFallback(
          GoogleFonts.notoSansThai(
            textStyle: colored.headlineMedium,
            fontWeight: FontWeight.w600,
          ),
          fredokaFamily,
        ),
        headlineSmall: withFallback(
          GoogleFonts.notoSansThai(
            textStyle: colored.headlineSmall,
            fontWeight: FontWeight.w600,
          ),
          fredokaFamily,
        ),
        titleLarge: withFallback(
          GoogleFonts.notoSansThai(
            textStyle: colored.titleLarge,
            fontWeight: FontWeight.w600,
          ),
          fredokaFamily,
        ),
        titleMedium: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.titleMedium),
          nunitoFamily,
        ),
        titleSmall: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.titleSmall),
          nunitoFamily,
        ),
        bodyLarge: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.bodyLarge),
          nunitoFamily,
        ),
        bodyMedium: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.bodyMedium),
          nunitoFamily,
        ),
        bodySmall: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.bodySmall),
          nunitoFamily,
        ),
        labelLarge: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.labelLarge),
          nunitoFamily,
        ),
        labelMedium: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.labelMedium),
          nunitoFamily,
        ),
        labelSmall: withFallback(
          GoogleFonts.notoSansThai(textStyle: colored.labelSmall),
          nunitoFamily,
        ),
      );
    }

    return colored.copyWith(
      displayLarge: withFallback(
        GoogleFonts.fredoka(textStyle: colored.displayLarge),
        thaiFamily,
      ),
      displayMedium: withFallback(
        GoogleFonts.fredoka(textStyle: colored.displayMedium),
        thaiFamily,
      ),
      displaySmall: withFallback(
        GoogleFonts.fredoka(textStyle: colored.displaySmall),
        thaiFamily,
      ),
      headlineLarge: withFallback(
        GoogleFonts.fredoka(
          textStyle: colored.headlineLarge,
          fontWeight: FontWeight.w600,
        ),
        thaiFamily,
      ),
      headlineMedium: withFallback(
        GoogleFonts.fredoka(
          textStyle: colored.headlineMedium,
          fontWeight: FontWeight.w600,
        ),
        thaiFamily,
      ),
      headlineSmall: withFallback(
        GoogleFonts.fredoka(
          textStyle: colored.headlineSmall,
          fontWeight: FontWeight.w600,
        ),
        thaiFamily,
      ),
      titleLarge: withFallback(
        GoogleFonts.fredoka(
          textStyle: colored.titleLarge,
          fontWeight: FontWeight.w600,
        ),
        thaiFamily,
      ),
      titleMedium: withFallback(
        GoogleFonts.nunito(textStyle: colored.titleMedium),
        thaiFamily,
      ),
      titleSmall: withFallback(
        GoogleFonts.nunito(textStyle: colored.titleSmall),
        thaiFamily,
      ),
      bodyLarge: withFallback(
        GoogleFonts.nunito(textStyle: colored.bodyLarge),
        thaiFamily,
      ),
      bodyMedium: withFallback(
        GoogleFonts.nunito(textStyle: colored.bodyMedium),
        thaiFamily,
      ),
      bodySmall: withFallback(
        GoogleFonts.nunito(textStyle: colored.bodySmall),
        thaiFamily,
      ),
      labelLarge: withFallback(
        GoogleFonts.nunito(textStyle: colored.labelLarge),
        thaiFamily,
      ),
      labelMedium: withFallback(
        GoogleFonts.nunito(textStyle: colored.labelMedium),
        thaiFamily,
      ),
      labelSmall: withFallback(
        GoogleFonts.nunito(textStyle: colored.labelSmall),
        thaiFamily,
      ),
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required bool isThai,
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required TextTheme textTheme,
  }) {
    final thaiFamily = _useSystemFont
        ? null
        : GoogleFonts.notoSansThai().fontFamily;
    final nunitoFamily =
        _useSystemFont ? null : GoogleFonts.nunito().fontFamily;
    final globalFontFamily = _useSystemFont
        ? null
        : (isThai ? thaiFamily : nunitoFamily);
    final globalFallback = _useSystemFont
        ? null
        : (isThai ? [?nunitoFamily] : [?thaiFamily]);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: globalFontFamily,
      fontFamilyFallback: globalFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface.withValues(alpha: 0.45),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 52),
          elevation: 0,
          backgroundColor: AppColors.ctaEnd,
          foregroundColor: AppColors.ink,
          textStyle: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: AppColors.ctaEnd,
          foregroundColor: AppColors.ink,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: colorScheme.onSurface,
          side: BorderSide(color: colorScheme.outlineVariant),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.peach;
          }
          return null;
        }),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return null;
        }),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        selectedColor: AppColors.peach,
        labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
      ),
    );
  }
}
