import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_constants.dart';

/// 系统 UI（状态栏 / 导航栏）沉浸式控制。
///
/// 职责：
/// - 竖屏：edge-to-edge（内容延伸到系统栏后方）+ 全透明状态栏/导航栏，
///   确保安卓底部"小白条"区域背景随内容正确过渡（而非变成白色）。
/// - 横屏：immersiveSticky 沉浸式，隐藏顶部状态栏，为内容/顶部 Tab 腾出空间。
/// - 仅作用于移动端（Android / iOS）；桌面端不处理系统栏。
abstract final class SystemUi {
  /// 透明的系统栏样式：状态栏与导航栏背景透明、图标用浅色（深色视频页可读）。
  /// 深色视频背景上使用浅色（白）系统图标；浅色页面由页面自身用
  /// [AnnotatedRegion<SystemUiOverlayStyle>] 覆盖为深色图标。
  static const SystemUiOverlayStyle transparent = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  /// 竖屏：edge-to-edge，透明系统栏（安卓底部手势条区域不再泛白）。
  static void applyPortrait() {
    if (AppConstants.isDesktop) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(transparent);
  }

  /// 横屏：沉浸式，隐藏状态栏（用户上滑边缘可临时唤出）。
  static void applyLandscape() {
    if (AppConstants.isDesktop) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setSystemUIOverlayStyle(transparent);
  }

  /// 按当前窗口/屏幕尺寸自动应用对应模式（横屏沉浸式 / 竖屏 edge-to-edge）。
  static void applyForSize(Size size) {
    if (size.width >= size.height) {
      applyLandscape();
    } else {
      applyPortrait();
    }
  }
}
