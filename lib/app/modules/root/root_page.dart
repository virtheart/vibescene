import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../widgets/custom_title_bar.dart';
import '../../widgets/glass_nav_bar.dart';
import '../home/home_page.dart';
import '../profile/profile_page.dart';
import '../search/search_controller.dart' as search;
import '../search/search_page.dart';
import '../theater/theater_page.dart';
import 'root_controller.dart';

/// 根页面：承载顶部自定义标题栏、底部悬浮液态玻璃导航栏与三个主页面。
///
/// - 标题栏与底部导航栏默认隐藏：点击页面内容切换显示/隐藏
///   （显示时点击内容立即隐藏，无需等待自动隐藏计时）；
///   点击控件（标题栏按钮 / 导航栏 tab）只重置计时，不隐藏。
/// - [GlassScaffold] 承载（官方推荐模式）：自动接线背景源与玻璃渲染层，
///   保证玻璃颜色/质感正确；内容延伸至玻璃导航栏后面供采样。
/// - 窗口外框圆角由原生层（MainFlutterWindow.swift）裁剪。
/// - 使用 [IndexedStack] 承载页面：切换底部导航时页面不会销毁，
///   各页面状态（滚动位置、表单内容等）都会保留。
class RootPage extends GetView<RootController> {
  const RootPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      // 关闭边缘渐隐，避免影响视频画面
      edgeFade: false,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        // 点击任意位置：切换 UI 显示并重置自动隐藏计时
        onPointerDown: (_) => controller.handleContentTap(),
        child: Stack(
          children: [
            // 页面内容：搜索框聚焦时才显示搜索页（与官方 demo 一致：
            // 点击搜索先折叠展开，再点击搜索框聚焦后才切到搜索页）
            Positioned.fill(
              child: Obx(
                () => controller.searchFocused.value
                    ? const SearchPage()
                    : IndexedStack(
                        index: controller.currentIndex.value,
                        children: const [
                          HomePage(),
                          TheaterPage(),
                          ProfilePage(),
                        ],
                      ),
              ),
            ),
            // 顶部自定义标题栏（仅桌面端，默认隐藏，向上滑出）
            if (AppConstants.isDesktop)
              Align(
                alignment: Alignment.topCenter,
                child: Obx(
                  () => _UiOverlay(
                    visible: controller.uiVisible.value,
                    hiddenOffset: const Offset(0, -1),
                    child: CustomTitleBar(
                      onControlTap: controller.handleControlTap,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      // 底部悬浮液态玻璃导航栏（默认隐藏，向下滑出）
      bottomBar: Obx(
        () => _UiOverlay(
          visible: controller.uiVisible.value,
          hiddenOffset: const Offset(0, 1),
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
          ),
        ),
      ),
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
