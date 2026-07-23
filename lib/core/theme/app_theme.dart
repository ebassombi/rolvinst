import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';
import 'app_gradients.dart';

class AppTheme {
  static const orangeVivid = Color(0xFF0F5FCC);
  static const orangeDark = Color(0xFF084298);
  static const amber = Color(0xFFFFB300);
  static const primary = orangeVivid;
  static const primaryDark = orangeDark;
  static const primaryLight = Color(0xFFE7F0FD);
  static const accent = amber;
  static const success = AppColors.success;
  static const warning = AppColors.warning;
  static const danger = AppColors.danger;
  static const info = AppColors.info;
  static const primaryOnDark = Color(0xFF8AB4F8);
  static const successOnDark = Color(0xFF66BB6A);
  static const warningOnDark = Color(0xFFFFB74D);
  static const dangerOnDark = Color(0xFFEF5350);
  static const infoOnDark = Color(0xFF64B5F6);
  static const purple = AppColors.purple;
  static const bgLight = Color(0xFFF0F2F5);
  static const bgDark = AppColors.backgroundPrimary;
  static const surfaceDark = AppColors.surfacePrimary;
  static const surfaceDark2 = AppColors.surfaceSecondary;
  static const cardBg = Color(0xFFFFFFFF);
  static const text300 = AppColors.textSecondary;
  static const text500 = Color(0xFF5F6368);
  static const textMuted = text500;
  static const borderLight = Color(0xFFD0D7DE);
  static const textPrimaryLight = Color(0xFF1C1E21);

  static const appGradient = AppGradients.primary;
  static const ctaGradient = AppGradients.primary;
  static const kpiGradient = AppGradients.darkCard;

  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = ThemeData(useMaterial3: true, brightness: brightness);
    final surface = isDark ? surfaceDark : Colors.white;
    final onSurface = isDark ? AppColors.textPrimary : textPrimaryLight;
    final muted = isDark ? AppColors.textSecondary : text500;

    final textTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: onSurface,
      displayColor: onSurface,
    ).copyWith(
      headlineLarge: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 32, color: onSurface),
      headlineMedium: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 28, color: onSurface),
      titleLarge: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 22, color: onSurface),
      bodyLarge: GoogleFonts.inter(fontSize: 16, color: onSurface),
      bodyMedium: GoogleFonts.inter(fontSize: 14, color: onSurface),
      bodySmall: GoogleFonts.inter(fontSize: 12, color: muted),
      labelLarge: GoogleFonts.inter(fontWeight: FontWeight.w700),
    );

    final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
      primary: isDark ? primaryOnDark : primary,
      onPrimary: isDark ? const Color(0xFF07111E) : Colors.white,
      primaryContainer: isDark ? const Color(0xFF14355D) : primaryLight,
      onPrimaryContainer: isDark ? Colors.white : primaryDark,
      secondary: amber,
      onSecondary: Colors.black,
      error: isDark ? dangerOnDark : danger,
      onError: isDark ? const Color(0xFF1A0A08) : Colors.white,
      surface: surface,
      onSurface: onSurface,
      outline: isDark ? AppColors.borderSoft : borderLight,
    );

    return base.copyWith(
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: isDark ? AppColors.backgroundPrimary : bgLight,
      canvasColor: surface,
      dividerColor: isDark ? AppColors.borderSoft : borderLight,
      disabledColor: isDark ? AppColors.textMuted : const Color(0xFF6E7781),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? surfaceDark : Colors.white,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: onSurface),
        actionsIconTheme: IconThemeData(color: onSurface),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: GoogleFonts.inter(
          color: onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: isDark ? AppColors.borderSoft : borderLight),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.inter(color: onSurface, fontSize: 20, fontWeight: FontWeight.w800),
        contentTextStyle: GoogleFonts.inter(color: onSurface, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        modalBarrierColor: Colors.black54,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: isDark ? primaryOnDark : primary,
          foregroundColor: isDark ? const Color(0xFF07111E) : Colors.white,
          disabledBackgroundColor: isDark ? const Color(0xFF39434D) : const Color(0xFFD7DCE2),
          disabledForegroundColor: isDark ? const Color(0xFFB6BEC7) : const Color(0xFF4B5563),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? primaryOnDark : primaryDark,
          side: BorderSide(color: isDark ? primaryOnDark : primary),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? const Color(0xFF8AB4F8) : primaryDark,
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: isDark ? primaryOnDark : primary,
        foregroundColor: isDark ? const Color(0xFF07111E) : Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.surfaceSecondary : Colors.white,
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: isDark ? const Color(0xFF9AA6B2) : const Color(0xFF6E7781)),
        helperStyle: TextStyle(color: muted),
        errorStyle: TextStyle(color: isDark ? dangerOnDark : danger, fontWeight: FontWeight.w600),
        prefixIconColor: isDark ? const Color(0xFF8AB4F8) : primaryDark,
        suffixIconColor: muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? AppColors.borderSoft : borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? AppColors.borderSoft : borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? primaryOnDark : primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? dangerOnDark : danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? dangerOnDark : danger, width: 2),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: isDark ? AppColors.surfaceSecondary : const Color(0xFFE7F0FD),
        selectedColor: isDark ? const Color(0xFF14355D) : const Color(0xFFD8E8FB),
        labelStyle: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
        side: BorderSide(color: isDark ? AppColors.borderSoft : borderLight),
      ),
      listTileTheme: ListTileThemeData(
        textColor: onSurface,
        iconColor: isDark ? const Color(0xFFB6C7DA) : const Color(0xFF4B5563),
        subtitleTextStyle: TextStyle(color: muted),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: isDark ? Colors.white : primaryDark,
        unselectedLabelColor: muted,
        indicatorColor: isDark ? primaryOnDark : primary,
        dividerColor: Colors.transparent,
      ),
      iconTheme: IconThemeData(color: isDark ? AppColors.textSecondary : const Color(0xFF4B5563)),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: isDark ? primaryOnDark : primaryDark,
        unselectedItemColor: muted,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
        type: BottomNavigationBarType.fixed,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: isDark ? const Color(0xFF14355D) : primaryLight,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(color: states.contains(WidgetState.selected) ? (isDark ? primaryOnDark : primaryDark) : muted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            color: states.contains(WidgetState.selected) ? (isDark ? primaryOnDark : primaryDark) : muted,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF26323D) : const Color(0xFF202124),
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        actionTextColor: const Color(0xFF8AB4F8),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(
          isDark ? AppColors.surfaceSecondary : primaryLight,
        ),
        headingTextStyle: TextStyle(
          color: isDark ? AppColors.textPrimary : primaryDark,
          fontWeight: FontWeight.w800,
        ),
        dataTextStyle: TextStyle(color: onSurface),
        dividerThickness: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return isDark ? AppColors.textMuted : const Color(0xFF6E7781);
          if (states.contains(WidgetState.selected)) return isDark ? const Color(0xFF07111E) : Colors.white;
          return isDark ? AppColors.textSecondary : const Color(0xFF4B5563);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return isDark ? const Color(0xFF39434D) : const Color(0xFFD7DCE2);
          if (states.contains(WidgetState.selected)) return isDark ? primaryOnDark : primary;
          return isDark ? AppColors.surfaceSecondary : const Color(0xFFC4CBD3);
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return isDark ? primaryOnDark : primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(isDark ? const Color(0xFF07111E) : Colors.white),
        side: BorderSide(color: isDark ? AppColors.textSecondary : const Color(0xFF4B5563), width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return isDark ? primaryOnDark : primary;
          return isDark ? AppColors.textSecondary : const Color(0xFF4B5563);
        }),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: onSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xFF202124),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: isDark ? primaryOnDark : primary),
    );
  }
}
