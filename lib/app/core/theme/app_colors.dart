import 'package:flutter/material.dart';

/// 品牌色（VibeScene · 戏浪系列）
///
/// 应用建议：
/// - [primary] 主色：导航栏、按钮、选中状态
/// - [brandGradient] 渐变：Logo 主色调、启动页背景
/// - [highlight] 金色：短剧角标、VIP 标识、奖励徽章
/// - [darkBackground] 深空黑：视频播放页背景，增强沉浸感
/// - [lightBackground] 极光白：个人中心等清爽界面
abstract final class AppColors {
  /// 主色 · 戏浪蓝：科技、信赖、深邃如海
  static const Color primary = Color(0xFF3C89E8);

  /// 辅助色 · 戏浪红：活力、情感、戏剧冲突
  static const Color accent = Color(0xFFFF5E7A);

  /// 渐变起点 · 戏浪蓝
  static const Color gradientStart = Color(0xFF3C89E8);

  /// 渐变终点 · 梦幻紫
  static const Color gradientEnd = Color(0xFFA855F7);

  /// 高亮色 · 金色：高光时刻、精品短剧
  static const Color highlight = Color(0xFFFFD700);

  /// 背景深色 · 深空黑：沉浸式观影背景
  static const Color darkBackground = Color(0xFF0B0E1A);

  /// 背景浅色 · 极光白：清爽界面
  static const Color lightBackground = Color(0xFFF5F7FF);

  /// 品牌蓝紫渐变（潮流、梦幻、沉浸感）
  static const LinearGradient brandGradient = LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
