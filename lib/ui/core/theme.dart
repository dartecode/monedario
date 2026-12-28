import 'package:flutter/material.dart';

abstract final class AppColors {
  static const brilliance = Color(0xFFFCFCFD);
  static const guardianAngel = Color(0xFFE4E1EB);
  static const airCastle = Color(0xFFD7D3EC);
  static const soap = Color(0xFFCEC8ED);
  static const pixieland = Color(0xFFB5ABC6);
  static const bougainvillea = Color(0xFF9781B4);

  // Deeper foregrounds keep small labels legible on the pastel surfaces.
  static const primary = Color(0xFF674B83);
  static const income = Color(0xFF507D71);
  static const expense = Color(0xFFA45478);
  static const transfer = Color(0xFF71639B);
  static const background = brilliance;
  static const ink = Color(0xFF292034);
  static const secondary = Color(0xFF71677E);
}

const _rounded = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
);
const _inputBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
  borderSide: BorderSide.none,
);

final monedarioTheme = ThemeData(
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        primaryContainer: AppColors.airCastle,
        onPrimaryContainer: AppColors.ink,
        secondary: AppColors.primary,
        secondaryContainer: AppColors.guardianAngel,
        onSecondaryContainer: AppColors.ink,
        tertiary: AppColors.transfer,
        tertiaryContainer: AppColors.soap,
        onTertiaryContainer: AppColors.ink,
        surface: Colors.white,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: AppColors.guardianAngel,
        surfaceContainerHighest: AppColors.airCastle,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.secondary,
        outline: AppColors.bougainvillea,
        outlineVariant: AppColors.guardianAngel,
        error: AppColors.expense,
      ),
  scaffoldBackgroundColor: AppColors.background,
  shadowColor: AppColors.primary.withValues(alpha: 0.12),
  useMaterial3: true,
  textTheme: const TextTheme(
    headlineLarge: TextStyle(
      fontSize: 32,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: -1,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
    headlineMedium: TextStyle(
      fontSize: 32,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: -1,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
    headlineSmall: TextStyle(
      fontSize: 20,
      height: 1.3,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
    ),
    titleLarge: TextStyle(
      fontSize: 20,
      height: 1.3,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
    ),
    titleMedium: TextStyle(
      fontSize: 14,
      height: 1.5,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      height: 1.5,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(
      fontSize: 14,
      height: 1.5,
      fontWeight: FontWeight.w400,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      height: 1.5,
      fontWeight: FontWeight.w400,
    ),
    bodySmall: TextStyle(
      fontSize: 12,
      height: 1.5,
      fontWeight: FontWeight.w400,
      color: AppColors.secondary,
    ),
    labelLarge: TextStyle(
      fontSize: 14,
      height: 1.4,
      fontWeight: FontWeight.w600,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      height: 1.4,
      fontWeight: FontWeight.w600,
    ),
    labelSmall: TextStyle(
      fontSize: 12,
      height: 1.4,
      fontWeight: FontWeight.w400,
    ),
  ).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
  cardTheme: const CardThemeData(
    color: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: _rounded,
    clipBehavior: Clip.antiAlias,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.background,
    foregroundColor: AppColors.ink,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleSpacing: 24,
    titleTextStyle: TextStyle(
      color: AppColors.ink,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: AppColors.guardianAngel.withValues(alpha: 0.5),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: _inputBorder,
    enabledBorder: _inputBorder,
    focusedBorder: _inputBorder.copyWith(
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
    errorBorder: _inputBorder.copyWith(
      borderSide: const BorderSide(color: AppColors.expense),
    ),
    focusedErrorBorder: _inputBorder.copyWith(
      borderSide: const BorderSide(color: AppColors.expense, width: 1.5),
    ),
    labelStyle: const TextStyle(color: AppColors.secondary, fontSize: 14),
    hintStyle: const TextStyle(color: AppColors.secondary, fontSize: 14),
    helperMaxLines: 3,
    errorMaxLines: 3,
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.bougainvillea,
      foregroundColor: AppColors.ink,
      minimumSize: const Size(48, 52),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 52),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      side: const BorderSide(color: AppColors.pixieland),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: AppColors.bougainvillea,
    foregroundColor: AppColors.ink,
    elevation: 2,
    highlightElevation: 3,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    indicatorColor: AppColors.airCastle,
    indicatorShape: const StadiumBorder(),
    height: 80,
    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TextStyle(
        fontSize: 12,
        height: 1.3,
        fontWeight: states.contains(WidgetState.selected)
            ? FontWeight.w600
            : FontWeight.w400,
        color: states.contains(WidgetState.selected)
            ? AppColors.primary
            : AppColors.secondary,
      ),
    ),
    iconTheme: WidgetStateProperty.resolveWith(
      (states) => IconThemeData(
        size: 24,
        color: states.contains(WidgetState.selected)
            ? AppColors.primary
            : AppColors.secondary,
      ),
    ),
  ),
  tabBarTheme: const TabBarThemeData(
    labelColor: AppColors.primary,
    unselectedLabelColor: AppColors.secondary,
    indicatorColor: AppColors.primary,
    dividerColor: AppColors.guardianAngel,
    labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    unselectedLabelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
  ),
  listTileTheme: const ListTileThemeData(
    contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    minLeadingWidth: 40,
    iconColor: AppColors.secondary,
    shape: _rounded,
  ),
  dividerTheme: const DividerThemeData(
    color: AppColors.guardianAngel,
    thickness: 1,
    space: 24,
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: AppColors.ink,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 0,
    contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    showDragHandle: true,
    dragHandleColor: AppColors.pixieland,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    shape: _rounded,
  ),
);
