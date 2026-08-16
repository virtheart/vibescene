import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// 根页面控制器：管理底部导航栏选中状态与 UI 自动隐藏。
class RootController extends GetxController {
  /// 当前选中的底部导航索引
  final RxInt currentIndex = 0.obs;

  /// 顶部标题栏 / 底部导航栏是否显示（默认隐藏，点击内容区切换）
  final RxBool uiVisible = false.obs;

  /// 搜索是否激活（激活时 tabs 折叠、搜索框展开、内容切换为搜索页）
  final RxBool searchActive = false.obs;

  /// 搜索框是否聚焦（可扩展：聚焦时显示"最近搜索"等）
  final RxBool searchFocused = false.obs;

  /// 底部导航栏内容感知亮度（浅色背景 → 浅色外观 → 黑色图标文字）。
  ///
  /// 视频页面（Home / Theater）为深色背景保持深色外观（白色图标文字）；
  /// 个人中心与搜索页为浅色背景，切换为浅色外观使图标文字自动变黑。
  final ValueNotifier<Brightness> navBrightness =
      ValueNotifier<Brightness>(Brightness.dark);

  /// 无操作后自动隐藏 UI 的时长
  static const Duration autoHideDuration = Duration(seconds: 6);

  Timer? _hideTimer;

  /// 切换底部导航（点击导航栏 tab，属控件操作：保持显示并重置计时）
  void changeIndex(int index) {
    currentIndex.value = index;
    // 切换 tab 时退出搜索态
    searchActive.value = false;
    searchFocused.value = false;
    _updateNavBrightness();
    handleControlTap();
  }

  /// 设置搜索激活状态
  void setSearchActive(bool active) {
    searchActive.value = active;
    _updateNavBrightness();
  }

  /// 设置搜索框聚焦状态
  void setSearchFocused(bool focused) {
    searchFocused.value = focused;
    _updateNavBrightness();
  }

  /// 根据当前页面与搜索状态刷新导航栏亮度。
  ///
  /// 搜索页在搜索框聚焦后展示（浅色背景），个人中心为浅色背景，
  /// 二者都切换为浅色外观（黑色图标文字）；其余为深色视频页。
  void _updateNavBrightness() {
    final isLightPage = searchFocused.value || currentIndex.value == 2;
    navBrightness.value = isLightPage ? Brightness.light : Brightness.dark;
  }

  /// 点击页面内容（空白区域）：切换 UI 显示状态。
  ///
  /// - UI 隐藏 → 显示，并启动自动隐藏计时；
  /// - UI 已显示 → 立即隐藏，无需等待 6 秒。
  void handleContentTap() {
    if (uiVisible.value) {
      _hideTimer?.cancel();
      uiVisible.value = false;
    } else {
      uiVisible.value = true;
      _startHideTimer();
    }
  }

  /// 点击控件（标题栏按钮 / 导航栏 tab）：保持显示并重置自动隐藏计时。
  void handleControlTap() {
    uiVisible.value = true;
    _startHideTimer();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(autoHideDuration, () {
      uiVisible.value = false;
    });
  }

  @override
  void onClose() {
    _hideTimer?.cancel();
    navBrightness.dispose();
    super.onClose();
  }
}
