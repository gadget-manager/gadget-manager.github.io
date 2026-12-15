// lib/utils/app_theme.dart

import 'package:flutter/material.dart';

class AppColors {
  static const primary   = Color(0xFF1a1a2e);
  static const accent    = Color(0xFF4a6cf7);
  static const surface   = Color(0xFFF8F9FA);
  static const cardBg    = Colors.white;
  static const profit    = Color(0xFF15803d);
  static const loss      = Color(0xFFdc2626);
  static const planBadge = Color(0xFF854d0e);
  static const star      = Color(0xFFF5B301);  // 評価の星（ゴールド）

  // ── ボタン・チップ用（黒の塗りつぶしは使わない）──
  static const navy        = Color(0xFF1F2557);  // サブボタン・選択中セグメントの文字
  static const blue        = Color(0xFF4A7FDB);  // 主要ボタン・選択中チップの塗り
  static const border      = Color(0xFFE5E7EB);  // サブボタン・未選択チップの枠
  static const segmentBg   = Color(0xFFF2F2F7);  // セグメントコントロールの背景
  static const segmentText = Color(0xFF8E8E93);  // 未選択セグメントの文字
}

/// ボタンの共通寸法
const double kButtonHeight = 44;
const double kButtonRadius = 12;

class AppTheme {
  static ThemeData get theme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: AppColors.surface,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.primary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.primary,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: const TextStyle(color: Color(0xFFBBBBBB)),
    ),
    // 主要ボタン（保存する／売却を記録など）：ブルーの塗り＋白文字
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(64, kButtonHeight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kButtonRadius)),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kButtonRadius)),
      ),
    ),
    // サブボタン（閉じる／編集など）：白背景＋薄いグレー枠＋ネイビー文字
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.navy,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size(64, kButtonHeight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kButtonRadius)),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
