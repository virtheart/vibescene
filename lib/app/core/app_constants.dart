import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

/// 全局布局常量
abstract final class AppConstants {
  /// 悬浮导航栏圆角（px）：胶囊观感，与窗口圆角视觉协调
  static const double navBarCornerRadius = 32;

  /// 底部导航栏胶囊高度（与 GlassNavBar 的 barHeight 一致）
  static const double navBarPillHeight = 56;

  /// 底部导航栏悬浮边距（左右 / 底部一致；"始终显示"模式减半）
  static const double navBarMargin = 20;

  /// "始终显示"模式下导航栏胶囊上边缘距屏幕底部的高度：
  /// 底部边距(减半) + 胶囊高度（不含胶囊上方空白边距）
  static const double navBarTopInset = navBarMargin / 2 + navBarPillHeight;

  /// "始终显示"模式下，底部覆盖层与导航栏上边缘之间的留白
  static const double navBarContentGap = 12;

  /// 是否桌面端（window_manager 仅支持 macOS/Windows/Linux）
  static final bool isDesktop =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  // ── 桌面端窗口尺寸（iPhone 14 竖屏比例 390:844）─────────────
  // 统一维护，避免 main.dart（初始化）与 app_video_player.dart
  // （全屏宽高互调）两处硬编码不一致。

  /// 竖屏窗口宽高比（宽 / 高）
  static const double windowAspectRatio = 390 / 844;

  /// 横屏窗口宽高比（宽 / 高，即竖屏宽高互换）
  static const double windowAspectRatioLandscape = 844 / 390;

  /// 竖屏默认 / 最小窗口尺寸（不能再比这更小）
  static const Size windowMinSize = Size(390, 844);

  /// 竖屏最大窗口尺寸
  static const Size windowMaxSize = Size(800, 1731);

  /// 横屏最小窗口尺寸（宽高互换）
  static const Size windowMinSizeLandscape = Size(844, 390);

  /// 横屏最大窗口尺寸（宽高互换）
  static const Size windowMaxSizeLandscape = Size(1731, 800);

  // ── 后端 API 配置 ─────────────────────────────────────────

  /// 后端服务地址（api.md：docker 宿主 IP + 映射端口 8100）
  static const String apiBaseUrl = 'http://192.168.1.25:8100';

  /// shared_preferences 中保存登录 token 的 key
  static const String authTokenKey = 'auth_token';

  /// shared_preferences 中保存登录用户信息的 key
  static const String authUserKey = 'auth_user';
}
