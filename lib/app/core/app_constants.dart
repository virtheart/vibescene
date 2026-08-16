import 'package:flutter/foundation.dart';

/// 全局布局常量
abstract final class AppConstants {
  /// 悬浮导航栏圆角（px）：胶囊观感，与窗口圆角视觉协调
  static const double navBarCornerRadius = 32;

  /// 是否桌面端（window_manager 仅支持 macOS/Windows/Linux）
  static final bool isDesktop = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);
}
