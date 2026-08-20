import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/app_constants.dart';
import '../search/search_controller.dart' as search;

/// 根页面控制器：管理底部导航栏选中状态、
/// UI hover 显隐、播放设置抽屉、搜索范围联动。
///
/// UI（顶部标题栏 / 底部导航栏）显隐规则：
/// - 鼠标移入顶部 / 底部感应区悬停 1 秒 → 显示；
/// - 鼠标移出（含导航栏 / 标题栏本体）超过 6 秒 → 隐藏；
/// - 播放设置抽屉打开期间强制隐藏。
class RootController extends GetxController
    with RouteAware, WidgetsBindingObserver, WindowListener {
  /// 当前选中的底部导航索引
  final RxInt currentIndex = 0.obs;

  /// 应用是否处于前台（resumed / 窗口未最小化且聚焦）。
  /// 进入后台 / 窗口最小化 / 失焦时暂停视频，恢复前台时继续播放。
  final RxBool appActive = true.obs;

  /// 顶部标题栏 / 底部导航栏是否显示
  final RxBool uiVisible = false.obs;

  /// 搜索是否激活（激活时 tabs 折叠、搜索框展开、内容切换为搜索页）
  final RxBool searchActive = false.obs;

  /// 搜索框是否聚焦（可扩展：聚焦时显示"最近搜索"等）
  final RxBool searchFocused = false.obs;

  /// 播放设置抽屉是否显示（长按视频 1 秒弹出）
  final RxBool drawerVisible = false.obs;

  /// 倍速快进中（长按左右两侧触发）：强制隐藏标题栏/导航栏/覆盖层全部 UI
  final RxBool boostActive = false.obs;

  /// 是否被二级页面（如登录页）覆盖：覆盖时暂停视频，返回时恢复
  final RxBool covered = false.obs;

  /// 底部导航栏内容感知亮度（浅色背景 → 浅色外观 → 黑色图标文字）。
  ///
  /// 视频页面（Home / Theater）为深色背景保持深色外观（白色图标文字）；
  /// 个人中心与搜索页为浅色背景，切换为浅色外观使图标文字自动变黑。
  final ValueNotifier<Brightness> navBrightness = ValueNotifier<Brightness>(
    Brightness.dark,
  );

  /// 鼠标移入感应区后显示 UI 的延时
  static const Duration hoverShowDelay = Duration(milliseconds: 500);

  /// 鼠标移出后隐藏 UI 的延时
  static const Duration hoverHideDelay = Duration(seconds: 6);

  Timer? _hoverShowTimer;
  Timer? _hoverHideTimer;

  /// 侧滑退出二次确认：是否已进入「再次滑动可退出」状态
  bool _exitArmed = false;

  /// 二次确认的 1 秒倒计时（超时取消本次退出状态）
  Timer? _exitTimer;

  @override
  void onInit() {
    super.onInit();
    // 应用生命周期：移动端前后台切换；桌面端窗口最小化 / 失焦
    WidgetsBinding.instance.addObserver(this);
    if (AppConstants.isDesktop) {
      windowManager.addListener(this);
    }
  }

  // ── 应用 / 窗口生命周期 ──────────────────────────────────────

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    appActive.value = state == AppLifecycleState.resumed;
  }

  @override
  void onWindowMinimize() => appActive.value = false;

  @override
  void onWindowRestore() => appActive.value = true;

  @override
  void onWindowFocus() => appActive.value = true;

  @override
  void onWindowBlur() => appActive.value = false;

  /// 切换底部导航（点击导航栏 tab，属控件操作：保持显示）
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

  /// 设置搜索框聚焦状态（聚焦时按当前页面设置搜索范围）
  void setSearchFocused(bool focused) {
    searchFocused.value = focused;
    if (focused) {
      // 搜索范围随发起页面：Home=短视频，Theater=短剧，Profile=综合
      final scope = switch (currentIndex.value) {
        0 => search.SearchScope.shortVideo,
        1 => search.SearchScope.drama,
        _ => search.SearchScope.all,
      };
      Get.find<search.SearchController>().setScope(scope);
      // 搜索框在导航栏内：聚焦期间保持导航栏可见，暂停 hover 隐藏计时
      _hoverShowTimer?.cancel();
      _hoverHideTimer?.cancel();
      uiVisible.value = true;
    }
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

  // ── hover 显隐 ────────────────────────────────────────────────

  /// 鼠标移入 UI 感应区（顶部 / 底部条带）或控件本体：
  /// 取消隐藏计时；UI 未显示时启动 1 秒显示计时。
  void onHoverEnter() {
    if (drawerVisible.value) return;
    _hoverHideTimer?.cancel();
    if (!uiVisible.value) {
      _hoverShowTimer?.cancel();
      _hoverShowTimer = Timer(hoverShowDelay, () {
        if (!drawerVisible.value) uiVisible.value = true;
      });
    }
  }

  /// 鼠标移出感应区 / 控件本体：取消显示计时，6 秒后隐藏。
  /// （搜索聚焦期间不隐藏：搜索框在导航栏内必须保持可见）
  void onHoverExit() {
    if (searchFocused.value) return;
    _hoverShowTimer?.cancel();
    _hoverHideTimer?.cancel();
    _hoverHideTimer = Timer(hoverHideDelay, () {
      if (!searchFocused.value) uiVisible.value = false;
    });
  }

  /// 立刻隐藏 UI（点击屏幕任意处，搜索聚焦期间除外）。
  void hideUiImmediately() {
    if (searchFocused.value) return;
    _hoverShowTimer?.cancel();
    _hoverHideTimer?.cancel();
    uiVisible.value = false;
  }

  /// 点击控件（标题栏按钮 / 导航栏 tab）或点击感应区（移动端无鼠标）：
  /// 显示 UI 并启动 6 秒自动隐藏计时。
  /// 桌面端鼠标悬停在导航栏上会持续取消该计时，不会误隐藏。
  void handleControlTap() {
    _hoverShowTimer?.cancel();
    uiVisible.value = true;
    _hoverHideTimer?.cancel();
    _hoverHideTimer = Timer(hoverHideDelay, () {
      if (!searchFocused.value) uiVisible.value = false;
    });
  }

  // ── 播放设置抽屉 ──────────────────────────────────────────────

  /// 打开播放设置抽屉（隐藏顶部/底部 UI 避免遮挡，暂停 hover 计时）
  void openDrawer() {
    _hoverShowTimer?.cancel();
    _hoverHideTimer?.cancel();
    uiVisible.value = false;
    drawerVisible.value = true;
  }

  /// 关闭播放设置抽屉
  void closeDrawer() => drawerVisible.value = false;

  /// 设置倍速快进状态：开启时强制隐藏全部 UI（含导航栏），并暂停 hover 计时，
  /// 避免加速期间 UI 弹回遮挡
  void setBoostActive(bool active) {
    boostActive.value = active;
    if (active) {
      _hoverShowTimer?.cancel();
      _hoverHideTimer?.cancel();
      uiVisible.value = false;
    }
  }

  // ── 系统返回（侧滑退出）──────────────────────────────────────

  /// 处理系统返回手势（Android 边缘侧滑 / iOS 边缘返回）：
  /// 1. 优先关闭已打开的浮层（播放设置抽屉 / 搜索）；
  /// 2. 其余走「二次侧滑退出」确认：首次侧滑 Toast「再次滑动可退出」，
  ///    1 秒内再次侧滑则直接退出应用；超 1 秒未操作则重置，下次仍需从首次开始。
  void handleBack() {
    if (drawerVisible.value) {
      closeDrawer();
      return;
    }
    if (searchFocused.value || searchActive.value) {
      setSearchFocused(false);
      setSearchActive(false);
      return;
    }
    if (_exitArmed) {
      _exitArmed = false;
      _exitTimer?.cancel();
      _exitApp();
      return;
    }
    _exitArmed = true;
    _showExitHint();
    _exitTimer = Timer(const Duration(seconds: 1), () {
      _exitArmed = false;
    });
  }

  /// 退出应用：桌面端关闭窗口，移动端结束 Activity（回到桌面）
  Future<void> _exitApp() async {
    if (AppConstants.isDesktop) {
      await windowManager.close();
    } else {
      SystemNavigator.pop();
    }
  }

  /// 底部居中 Toast 提示（类似系统 Toast，无标题、短时长）
  void _showExitHint() {
    Get.rawSnackbar(
      message: '再次滑动可退出',
      messageText: const Text(
        '再次滑动可退出',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          decoration: TextDecoration.none,
        ),
      ),
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: Colors.black87,
      borderRadius: 24,
      margin: const EdgeInsets.fromLTRB(96, 0, 96, 140),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      duration: const Duration(seconds: 1),
    );
  }

  // ── 路由覆盖（二级页面压栈 / 返回）───────────────────────────

  /// 有二级页面（如登录页）压栈到本页之上：标记被覆盖 → 暂停视频
  @override
  void didPushNext() {
    covered.value = true;
  }

  /// 上层二级页面弹出，回到本页：取消覆盖 → 恢复播放
  @override
  void didPopNext() {
    covered.value = false;
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    if (AppConstants.isDesktop) {
      windowManager.removeListener(this);
    }
    _hoverShowTimer?.cancel();
    _hoverHideTimer?.cancel();
    _exitTimer?.cancel();
    navBrightness.dispose();
    super.onClose();
  }
}
