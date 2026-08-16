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
  static const double navBarTopInset =
      navBarMargin / 2 + navBarPillHeight;

  /// "始终显示"模式下，底部覆盖层与导航栏上边缘之间的留白
  static const double navBarContentGap = 12;

  /// 是否桌面端（window_manager 仅支持 macOS/Windows/Linux）
  static final bool isDesktop = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);
}
