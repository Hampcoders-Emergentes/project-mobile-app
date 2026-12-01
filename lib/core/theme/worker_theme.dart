import 'package:flutter/material.dart';

import 'app_theme.dart';

abstract final class WorkerTheme {
  static const logoAsset = 'assets/brand/electrolink-mark.png';
  static const controlSize = 56.0;
  static const loadingButtonWidth = 280.0;
  static const loadingButtonRadius = 16.0;
  static const glassRadius = 34.0;
  static const glassHeight = 72.0;
  static const glassMargin = 24.0;
  static const glassInsetTop = 8.0;
  static const glassInsetBottom = 12.0;
  static const touchTarget = 48.0;
  static const glassMaxWidth = 600.0;

  static const navy = AppColors.darkNavy;
  static const blue = AppColors.primaryBlue;
  static const paleBlue = AppColors.drawerActiveBg;
  static const canvas = AppColors.background;
  static const ink = AppColors.darkText;
  static const muted = AppColors.grayText;
  static const line = AppColors.borderLight;

  static const danger = AppColors.errorRed;
  static final dangerSurface = AppColors.criticalBg;
  static const caution = AppColors.darkNavy;
  static final cautionSurface = AppColors.warningSurface;
  static const success = AppColors.darkNavy;
  static final successSurface = Color.alphaBlend(
    AppColors.greenBg,
    AppColors.surface,
  );

  static ThemeData get light {
    final base = AppTheme.workerLightTheme;
    final colors = base.colorScheme;
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: navy,
        foregroundColor: AppColors.surface,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      dividerColor: line,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(const ElectroTokens().chipRadius),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF64748B)),
          borderRadius: BorderRadius.circular(const ElectroTokens().chipRadius),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              const ElectroTokens().chipRadius,
            ),
          ),
          textStyle: base.textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: colors.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
