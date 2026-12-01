import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const background = Color(0xFFF7F9FF);
  static const surface = Colors.white;
  static const darkNavy = Color(0xFF182442);
  static const primaryBlue = Color(0xFF1E40AF);
  static const accentYellow = Color(0xFFFCE18F);
  static const yellowBg = Color(0x33F59E0B);
  static const yellowBorder = Color(0x4DF59E0B);
  static const green = Color(0xFF10B981);
  static const greenBg = Color(0x1A10B981);
  static const greenBorder = Color(0x3310B981);
  static const grayText = Color(0xFF45464E);
  static const darkText = Color(0xFF161C23);
  static const lightGray = Color(0xFFE8EEF7);
  static const borderLight = Color(0xFFC6C6CE);
  static const lightBlueText = Color(0xFFBAC6EC);
  static const appBarBg = Color(0xFFF6F9FF);
  static const profileBg = Color(0xFFDBE3ED);

  static const drawerBg = Color(0xFFEDF4FE);
  static const drawerActiveBg = Color(0xFFBDDEFE);
  static const drawerActiveText = Color(0xFF43627E);
  static const brandLogoBg = Color(0xFF2E3A59);
  static const errorRed = Color(0xFFBA1A1A);
  static final criticalBg = Color.alphaBlend(
    errorRed.withValues(alpha: 0.08),
    surface,
  );
  static final criticalBorder = Color.alphaBlend(
    errorRed.withValues(alpha: 0.32),
    surface,
  );
  static final warningSurface = Color.alphaBlend(yellowBg, surface);
  static final warningBorder = Color.alphaBlend(yellowBorder, surface);
  static final headerTint = Color.alphaBlend(
    primaryBlue.withValues(alpha: 0.24),
    darkNavy,
  );
  static const idText = Color(0xFF42617D);
  static const planBadgeBg = Color(0x52C2C2C2);
  static const planBadgeText = Color(0xFF231B00);
}

class AppTheme {
  static ThemeData get lightTheme => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryBlue,
      surface: AppColors.background,
    ),
    textTheme: _typography(),
  );

  static ThemeData get workerLightTheme {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.primaryBlue)
        .copyWith(
          primary: AppColors.primaryBlue,
          onPrimary: AppColors.surface,
          primaryContainer: AppColors.drawerActiveBg,
          onPrimaryContainer: AppColors.darkNavy,
          surface: AppColors.surface,
          onSurface: AppColors.darkText,
          onSurfaceVariant: AppColors.grayText,
          surfaceContainerHighest: AppColors.lightGray,
          outline: AppColors.idText,
          outlineVariant: AppColors.borderLight,
          error: AppColors.errorRed,
          errorContainer: AppColors.criticalBg,
          onErrorContainer: AppColors.errorRed,
          shadow: AppColors.primaryBlue,
        );
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: scheme,
      extensions: const [ElectroTokens()],
    );
    return base.copyWith(textTheme: _typography(base.textTheme));
  }

  static TextTheme _typography([TextTheme? base]) {
    final headline = GoogleFonts.hankenGrotesk(
      fontSize: 24,
      fontWeight: FontWeight.bold,
      color: AppColors.darkNavy,
      letterSpacing: -0.6,
    );
    return GoogleFonts.interTextTheme(base).copyWith(
      headlineLarge: headline,
      titleLarge: base == null ? null : headline.copyWith(fontSize: 22),
    );
  }
}

@immutable
class ElectroTokens extends ThemeExtension<ElectroTokens> {
  const ElectroTokens({
    this.spacing = 16,
    this.gap = 8,
    this.sectionGap = 24,
    this.cardRadius = 20,
    this.chipRadius = 12,
  });

  final double spacing;
  final double gap;
  final double sectionGap;
  final double cardRadius;
  final double chipRadius;

  static ElectroTokens of(BuildContext context) =>
      Theme.of(context).extension<ElectroTokens>() ?? const ElectroTokens();

  List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: AppColors.primaryBlue.withValues(alpha: 0.07),
      blurRadius: spacing,
      offset: Offset(0, gap / 2),
    ),
  ];

  @override
  ElectroTokens copyWith({
    double? spacing,
    double? gap,
    double? sectionGap,
    double? cardRadius,
    double? chipRadius,
  }) => ElectroTokens(
    spacing: spacing ?? this.spacing,
    gap: gap ?? this.gap,
    sectionGap: sectionGap ?? this.sectionGap,
    cardRadius: cardRadius ?? this.cardRadius,
    chipRadius: chipRadius ?? this.chipRadius,
  );

  @override
  ElectroTokens lerp(covariant ElectroTokens? other, double t) => other == null
      ? this
      : ElectroTokens(
          spacing: spacing + (other.spacing - spacing) * t,
          gap: gap + (other.gap - gap) * t,
          sectionGap: sectionGap + (other.sectionGap - sectionGap) * t,
          cardRadius: cardRadius + (other.cardRadius - cardRadius) * t,
          chipRadius: chipRadius + (other.chipRadius - chipRadius) * t,
        );
}
