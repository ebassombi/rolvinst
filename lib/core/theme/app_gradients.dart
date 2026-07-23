import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppGradients {
  static const primary = LinearGradient(
    colors: [AppColors.orangeBright, AppColors.orangeDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const darkCard = LinearGradient(
    colors: [AppColors.surfaceBrown, AppColors.surfacePrimary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const success = LinearGradient(colors: [Color(0xFF2E7D32), AppColors.success]);
  static const info = LinearGradient(colors: [Color(0xFF1976D2), AppColors.info]);
  static const danger = LinearGradient(colors: [Color(0xFFD32F2F), AppColors.danger]);
  static const purple = LinearGradient(colors: [Color(0xFF9C27B0), AppColors.purple]);
}
