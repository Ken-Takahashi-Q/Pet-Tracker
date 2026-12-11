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

/// Material 3 light & dark themes with Fredoka/Nunito (EN) and Prompt/NotoSansThai (TH).
abstract final class AppTheme {
  static TextStyle headingStyle({
    double fontSize = 22,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    return GoogleFonts.fredoka(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
    );
  }

  static ThemeData get light => lightTheme();
  static ThemeData get dark => darkTheme();

  static ThemeData lightTheme({bool isThai = false}) {
    final base = ThemeData.light(useMaterial3: true);
    final textTheme = _applyFonts(base.textTheme, AppColors.ink, isThai: isThai);
    return _buildTheme(
      brightness: Brightness.light,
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
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = _applyFonts(
      base.textTheme,
      const Color(0xFFF5EFE8),
      isThai: isThai,
    );
    return _buildTheme(
      brightness: Brightness.dark,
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

    if (isThai) {
      return colored.copyWith(
        displayLarge: GoogleFonts.prompt(textStyle: colored.displayLarge),
        displayMedium: GoogleFonts.prompt(textStyle: colored.displayMedium),
        displaySmall: GoogleFonts.prompt(textStyle: colored.displaySmall),
        headlineLarge: GoogleFonts.prompt(
          textStyle: colored.headlineLarge,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: GoogleFonts.prompt(
          textStyle: colored.headlineMedium,
          fontWeight: FontWeight.w600,
        ),
        headlineSmall: GoogleFonts.prompt(
          textStyle: colored.headlineSmall,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: GoogleFonts.prompt(
          textStyle: colored.titleLarge,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: GoogleFonts.notoSansThai(textStyle: colored.titleMedium),
        titleSmall: GoogleFonts.notoSansThai(textStyle: colored.titleSmall),
        bodyLarge: GoogleFonts.notoSansThai(textStyle: colored.bodyLarge),
        bodyMedium: GoogleFonts.notoSansThai(textStyle: colored.bodyMedium),
        bodySmall: GoogleFonts.notoSansThai(textStyle: colored.bodySmall),
        labelLarge: GoogleFonts.notoSansThai(textStyle: colored.labelLarge),
        labelMedium: GoogleFonts.notoSansThai(textStyle: colored.labelMedium),
        labelSmall: GoogleFonts.notoSansThai(textStyle: colored.labelSmall),
      );
    }

    return colored.copyWith(
      displayLarge: GoogleFonts.fredoka(textStyle: colored.displayLarge),
      displayMedium: GoogleFonts.fredoka(textStyle: colored.displayMedium),
      displaySmall: GoogleFonts.fredoka(textStyle: colored.displaySmall),
      headlineLarge: GoogleFonts.fredoka(
        textStyle: colored.headlineLarge,
        fontWeight: FontWeight.w600,
      ),
      headlineMedium: GoogleFonts.fredoka(
        textStyle: colored.headlineMedium,
        fontWeight: FontWeight.w600,
      ),
      headlineSmall: GoogleFonts.fredoka(
        textStyle: colored.headlineSmall,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: GoogleFonts.fredoka(
        textStyle: colored.titleLarge,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: GoogleFonts.nunito(textStyle: colored.titleMedium),
      titleSmall: GoogleFonts.nunito(textStyle: colored.titleSmall),
      bodyLarge: GoogleFonts.nunito(textStyle: colored.bodyLarge),
      bodyMedium: GoogleFonts.nunito(textStyle: colored.bodyMedium),
      bodySmall: GoogleFonts.nunito(textStyle: colored.bodySmall),
      labelLarge: GoogleFonts.nunito(textStyle: colored.labelLarge),
      labelMedium: GoogleFonts.nunito(textStyle: colored.labelMedium),
      labelSmall: GoogleFonts.nunito(textStyle: colored.labelSmall),
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required TextTheme textTheme,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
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
        color: colorScheme.surface.withValues(alpha: 0.55),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
