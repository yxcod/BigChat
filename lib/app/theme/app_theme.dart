import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'android_display_polish.dart';
import 'app_colors.dart';

TextTheme? _androidRefinedTextTheme(Brightness brightness) {
  if (!AndroidDisplayPolish.isAndroidPolishActive) return null;
  final iosTypography = Typography.material2018(platform: TargetPlatform.iOS);
  final base = brightness == Brightness.dark
      ? iosTypography.white
      : iosTypography.black;
  TextStyle? tune(TextStyle? s) => s?.copyWith(
    fontFamilyFallback: AndroidDisplayPolish.preferredCjkFontFallbacks,
  );
  return base.copyWith(
    displayLarge: tune(base.displayLarge),
    displayMedium: tune(base.displayMedium),
    displaySmall: tune(base.displaySmall),
    headlineLarge: tune(base.headlineLarge),
    headlineMedium: tune(base.headlineMedium),
    headlineSmall: tune(base.headlineSmall),
    titleLarge: tune(base.titleLarge),
    titleMedium: tune(base.titleMedium),
    titleSmall: tune(base.titleSmall),
    bodyLarge: tune(base.bodyLarge),
    bodyMedium: tune(base.bodyMedium),
    bodySmall: tune(base.bodySmall),
    labelLarge: tune(base.labelLarge),
    labelMedium: tune(base.labelMedium),
    labelSmall: tune(base.labelSmall),
  );
}

const _unifiedPageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
  },
);

class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.primary,
          secondary: AppColors.primary,
          surface: AppColors.surface,
          error: AppColors.danger,
        );

    return ThemeData(
      useMaterial3: false,
      colorScheme: colorScheme,
      textTheme: _androidRefinedTextTheme(Brightness.light),
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.black.withValues(alpha: 0.045),
      pageTransitionsTheme: _unifiedPageTransitions,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.pageBackground,
      dividerColor: AppColors.divider,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionHandleColor: AppColors.primary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static ThemeData get dark {
    const surface = Color(0xFF1C1F22);
    const background = Color(0xFF111315);
    const primaryText = Color(0xFFF2F3F5);
    const secondaryText = Color(0xFFA5ABB3);
    const divider = Color(0xFF30343A);

    final colorScheme = const ColorScheme.dark().copyWith(
      primary: AppColors.primary,
      secondary: AppColors.primary,
      surface: surface,
      onSurface: primaryText,
      onSurfaceVariant: secondaryText,
      outlineVariant: divider,
      error: AppColors.danger,
    );

    return ThemeData(
      useMaterial3: false,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      textTheme: _androidRefinedTextTheme(Brightness.dark),
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.white.withValues(alpha: 0.06),
      pageTransitionsTheme: _unifiedPageTransitions,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      cardColor: surface,
      dividerColor: divider,
      dialogTheme: const DialogThemeData(backgroundColor: surface),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: primaryText,
        elevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: secondaryText,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        fillColor: Color(0xFF24282D),
        hintStyle: TextStyle(color: secondaryText),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionHandleColor: AppColors.primary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF34383E),
        contentTextStyle: TextStyle(color: primaryText),
      ),
    );
  }
}
