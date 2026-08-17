import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/app_route_observer.dart';
import '../../widgets/custom_title_bar.dart';
import '../../widgets/glass_nav_bar.dart';
import '../../widgets/playback_settings_drawer.dart';
import '../home/home_page.dart';
import '../profile/profile_page.dart';
import '../search/search_controller.dart' as search;
import '../search/search_page.dart';
import '../theater/theater_page.dart';
import 'playback_settings_controller.dart';
import 'root_controller.dart';

/// 根页面：承载顶部自定义标题栏、底部悬浮液态玻璃导航栏与三个主页面。
///
/// - UI 显隐（hover 驱动）：鼠标移入顶部/底部感应区悬停 1 秒显示，
///   移出 6 秒隐藏；导航栏/标题栏本体悬停保持显示；
///   播放设置抽屉打开期间强制隐藏。
/// - 视频手势（AppVideoPlayer 内部处理）：单击暂停/播放、
///   拖动/滚轮切集、长按 1 秒弹出设置抽屉。
/// - [GlassScaffold] 承载（官方推荐模式）：自动接线背景源与玻璃渲染层，
///   保证玻璃颜色/质感正确；内容延伸至玻璃导航栏后面供采样。
/// - 窗口外框圆角由原生层（MainFlutterWindow.swift）裁剪。
/// - 使用 [IndexedStack] 承载页面（常驻不销毁）：切换底部导航时页面状态
///   保留；通过 [HomePage.active] / [TheaterPage.active] 控制视频
///   暂停 / 恢复，搜索页与设置抽屉以覆盖层形式叠加。
class RootPage extends StatefulWidget {
  const RootPage({super.key});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  RootController get controller => Get.find<RootController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 订阅路由观察者：感知本页是否被二级页面（如登录页）覆盖，覆盖时暂停视频
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      appRouteObserver.subscribe(controller, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 拦截系统返回手势（Android 边缘侧滑 / iOS 边缘返回），交给控制器处理：
      // 优先关闭浮层，否则走"二次侧滑退出"确认（首次提示、1 秒内再次侧滑才退出）。
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        controller.handleBack();
      },
      child: GlassScaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        // 内容全屏延伸（视频延伸到导航栏后面供玻璃折射采样），
        // body 不被 bottomBar 槽位顶起——抽屉/弹层才能贴住屏幕真实底部
        extendBody: true,
        // 关闭边缘渐隐，避免影响视频画面
        edgeFade: false,
        body: Stack(
          children: [
            // 主页面（常驻 IndexedStack 保状态）
            Positioned.fill(
              child: Obx(() {
                final index = controller.currentIndex.value;
                final searching = controller.searchFocused.value;
                // 被二级页面（登录页等）覆盖时暂停视频
                final covered = controller.covered.value;
                return IndexedStack(
                  index: index,
                  children: [
                    // active：当前 tab 且无搜索覆盖、未被二级页面覆盖时才播放
                    HomePage(active: index == 0 && !searching && !covered),
                    TheaterPage(active: index == 1 && !searching && !covered),
                    const ProfilePage(),
                  ],
                );
              }),
            ),
            // UI 立即隐藏层：UI（标题栏/导航栏）显示期间拦截全屏点击，
            // 点击任意处立刻隐藏 UI 且不透传（视频单击暂停/播放不受影响：
            // UI 隐藏时本层 IgnorePointer，事件直达视频）。
            // 层级位于主页面之上、搜索页/抽屉之下，互不干扰，便于后续扩展。
            Positioned.fill(
              child: Obx(
                () => controller.uiVisible.value
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: controller.hideUiImmediately,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            // 搜索页覆盖层（聚焦后覆盖主内容，主内容不销毁仅暂停）
            Positioned.fill(
              child: Obx(
                () => controller.searchFocused.value
                    ? const SearchPage()
                    : const SizedBox.shrink(),
              ),
            ),
            // 播放设置抽屉（最顶层，长按视频 1 秒弹出）
            Positioned.fill(
              child: Obx(
                () => controller.drawerVisible.value
                    ? _DrawerOverlay(onClose: controller.closeDrawer)
                    : const SizedBox.shrink(),
              ),
            ),
            // 顶部感应区（仅桌面）：鼠标悬停 0.5 秒显示标题栏，点击也可显示（移动端）
            // （UI 显示时忽略，由标题栏本体 hover 接管保持；高度 24：贴边窄条，
            //  位于 Theater 顶部 Tab 上方空区域，不与内容重叠）
            if (AppConstants.isDesktop)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 24,
                child: Obx(
                  () => IgnorePointer(
                    ignoring: controller.uiVisible.value,
                    child: _HoverZone(
                      onEnter: controller.onHoverEnter,
                      onExit: controller.onHoverExit,
                      onTap: controller.handleControlTap,
                    ),
                  ),
                ),
              ),
            // 底部感应区：鼠标悬停 0.5 秒显示导航栏，点击也可显示（移动端无鼠标）
            // （UI 显示时忽略，由导航栏本体 hover 接管保持；高度 32：贴边窄条，
            //  位于信息栏/完整剧集卡下方空区域，不与内容重叠）
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 32,
              child: Obx(
                () => IgnorePointer(
                  ignoring: controller.uiVisible.value,
                  child: _HoverZone(
                    onEnter: controller.onHoverEnter,
                    onExit: controller.onHoverExit,
                    onTap: controller.handleControlTap,
                  ),
                ),
              ),
            ),
            // 顶部自定义标题栏（仅桌面端，默认隐藏，向上滑出）。
            // 倍速快进期间强制隐藏
            if (AppConstants.isDesktop)
              Align(
                alignment: Alignment.topCenter,
                child: Obx(
                  () => _UiOverlay(
                    visible:
                        controller.uiVisible.value &&
                        !controller.boostActive.value,
                    hiddenOffset: const Offset(0, -1),
                    child: _HoverKeep(
                      onEnter: controller.onHoverEnter,
                      onExit: controller.onHoverExit,
                      child: CustomTitleBar(
                        onControlTap: controller.handleControlTap,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        // 底部悬浮液态玻璃导航栏（默认隐藏，向下滑出；本体悬停保持显示）。
        // "始终显示底部导航栏"开启后常驻显示（设置抽屉打开期间除外），
        // 并减半左右/底部悬浮边距（与覆盖层上移避让配合）。
        bottomBar: Obx(() {
          final settings = Get.find<PlaybackSettingsController>();
          final alwaysNav = settings.alwaysShowNavBar.value;
          // 常驻显示：不受 hover 显隐影响；设置抽屉打开时让位避免遮挡；
          // 倍速快进期间强制隐藏
          final navVisible =
              (controller.uiVisible.value ||
                  (alwaysNav && !controller.drawerVisible.value)) &&
              !controller.boostActive.value;
          final margin = alwaysNav
              ? AppConstants.navBarMargin / 2
              : AppConstants.navBarMargin;
          return _UiOverlay(
            visible: navVisible,
            hiddenOffset: const Offset(0, 1),
            child: _HoverKeep(
              onEnter: controller.onHoverEnter,
              onExit: controller.onHoverExit,
              child: GlassNavBar(
                currentIndex: controller.currentIndex.value,
                onSelect: controller.changeIndex,
                searchActive: controller.searchActive.value,
                onSearchToggle: controller.setSearchActive,
                onSearchFocusChanged: controller.setSearchFocused,
                // 内容感知亮度：浅色页面（个人中心/搜索页）→ 黑色图标文字
                brightnessOverride: controller.navBrightness,
                // 搜索输入转发给 SearchController
                onQueryChanged: Get.find<search.SearchController>().setQuery,
                onSearchSubmitted: Get.find<search.SearchController>().submit,
                // 悬浮边距：始终显示模式左右/底部减半
                horizontalPadding: margin,
                verticalPadding: margin,
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// hover 感应条带：鼠标悬停显示 UI；点击也可显示（移动端无鼠标）。
/// MouseRegion 不拦截下层事件（视频手势不受影响），点击由 GestureDetector 拦截。
class _HoverZone extends StatelessWidget {
  const _HoverZone({
    required this.onEnter,
    required this.onExit,
    required this.onTap,
  });

  final VoidCallback onEnter;
  final VoidCallback onExit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        opaque: false,
        onEnter: (_) => onEnter(),
        onExit: (_) => onExit(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// 控件本体 hover 保持（显示中的标题栏 / 导航栏上悬停或移动不隐藏）
class _HoverKeep extends StatelessWidget {
  const _HoverKeep({
    required this.onEnter,
    required this.onExit,
    required this.child,
  });

  final VoidCallback onEnter;
  final VoidCallback onExit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: false,
      onEnter: (_) => onEnter(),
      onHover: (_) => onEnter(), // 悬停期间移动持续取消隐藏计时
      onExit: (_) => onExit(),
      child: child,
    );
  }
}

/// 设置抽屉覆盖层：底部滑入 + 淡入
class _DrawerOverlay extends StatelessWidget {
  const _DrawerOverlay({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionalTranslation(
              translation: Offset(0, 1 - t),
              child: child,
            ),
          ),
        );
      },
      child: PlaybackSettingsDrawer(onClose: onClose),
    );
  }
}

/// 顶部/底部浮层：显示时滑入淡入，隐藏时滑出淡出且不响应点击
class _UiOverlay extends StatelessWidget {
  const _UiOverlay({
    required this.visible,
    required this.hiddenOffset,
    required this.child,
  });

  final bool visible;
  final Offset hiddenOffset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : hiddenOffset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: child,
        ),
      ),
    );
  }
}
