import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'widgets/campus_background.dart';

/// Check&Tick colours: navy, purple and gold.
class AppColors {
  static const navy = Color(0xFF002E6E);
  static const purple = Color(0xFF592BCA);
  static const blue = Color(0xFF1A66E0);
  static const gold = Color(0xFFFDB913);
  static const border = Color(0xFFDEE2EC);

  /// Starts navy so it blends into the app bar above it.
  static const headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomRight,
    colors: [navy, purple],
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.navy).copyWith(
    primary: AppColors.navy,
    onPrimary: Colors.white,
    secondary: AppColors.purple,
    onSecondary: Colors.white,
    tertiary: AppColors.gold,
    onTertiary: AppColors.navy,
    secondaryContainer: const Color(0xFFE6DEFB),
    onSecondaryContainer: const Color(0xFF2E1470),
    surface: Colors.white,
    surfaceContainerHighest: const Color(0xFFE6EBF5),
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    // Every page gets its campus background from the transitions below.
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CampusTransitionsBuilder(PredictiveBackPageTransitionsBuilder()),
      TargetPlatform.iOS: CampusTransitionsBuilder(CupertinoPageTransitionsBuilder()),
      TargetPlatform.windows: CampusTransitionsBuilder(ZoomPageTransitionsBuilder()),
      TargetPlatform.macOS: CampusTransitionsBuilder(CupertinoPageTransitionsBuilder()),
      TargetPlatform.linux: CampusTransitionsBuilder(ZoomPageTransitionsBuilder()),
    }),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Color(0xFFB9C7E0),
      indicatorColor: AppColors.gold,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: field(AppColors.border),
      enabledBorder: field(const Color(0xFFB8C0D0)),
      focusedBorder: field(AppColors.purple, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        backgroundColor: AppColors.purple,
        foregroundColor: Colors.white,
        shape: rounded,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: AppColors.navy,
        side: const BorderSide(color: AppColors.navy),
        shape: rounded,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: AppColors.blue)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.purple,
      foregroundColor: Colors.white,
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
