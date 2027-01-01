import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const red = Color(0xffdc2647);
  static const ink = Color(0xff122743);
  static const muted = Color(0xff566981);
  static const teal = Color(0xff00796f);
  static const blue = Color(0xff305fc6);
  static const violet = Color(0xff6a4ab3);
  static const line = Color(0xffdfe6ef);
  static const paper = Color(0xfff6f8fc);
  static const white = Colors.white;
  static const errorSurface = Color(0xfffff0f2);
  static const tourSurface = Color(0xffe9f1fc);
}

class AppSpacing {
  AppSpacing._();

  static const space = SizedBox(height: 16);
  static const small = SizedBox(height: 8);
  static const gap = SizedBox(width: 12);
}

BorderRadius appRadius([double n = 20]) => BorderRadius.circular(n);

class AppTheme {
  AppTheme._();

  static ThemeData light() => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.red,
      primary: AppColors.red,
      surface: AppColors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.white,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 1.5,
      shadowColor: Color(0x33000000),
      titleTextStyle: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.white,
      border: OutlineInputBorder(borderRadius: appRadius(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: appRadius(15),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      labelStyle: const TextStyle(color: AppColors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 17),
    ),
  );
}
