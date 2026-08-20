import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_video_player.dart';
import '../../widgets/video_feed.dart';
import '../../widgets/video_grid.dart';
import '../root/root_controller.dart';
import 'theater_controller.dart';

/// Theater 短剧页面：
/// - 纵向翻页视频信息流铺满全屏（含声音），每页内嵌底部覆盖层
///   （左信息栏 + 右操作栏），随视频一起滑动
/// - 顶部液态玻璃 Tab（真人剧 / 漫剧）悬浮视频上层，宽度约屏宽一半并居中，
///   玻璃质感与底部导航栏一致（LiquidGlassSettings）
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
/// - 右上角切换按钮：视频流 ↔ Grid视图
class TheaterPage extends GetView<TheaterController> {
  const TheaterPage({super.key, this.active = true});

  /// 页面是否激活（激活播放，失焦暂停）
  final bool active;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width >= size.height;
    // 顶部 chrome（居中 Tab / 右侧切换按钮 / 退出横屏）统一垂直对齐到同一中心线：
    // 桌面端距安全区 48（与首页一致）；移动端收紧到 24，避免状态栏较高时
    // Tab 与顶部安全区之间留出过多空白。
    final topSafe = MediaQuery.of(context).padding.top;
    final chromeCenter = topSafe + (AppConstants.isDesktop ? 48.0 : 24.0);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          // 视频信息流 or Grid视图：根据 showGridView 切换
          Positioned.fill(
            child: Obx(() {
              if (controller.showGridView.value) {
                // Grid视图：两列宫格，点击进入播放
                return VideoGrid(
                  items: controller.playlist,
                  onTap: (index) => _playVideo(context, index),
                  onLoadMore: () {
                    final typeId = controller.tabs.value[controller.tabIndex.value]['typeId'] as int;
                    controller.loadMore(typeId);
                  },
                );
              }
              // 视频流：纵向翻页
              return VideoFeed(
                key: ValueKey('theater_${controller.tabIndex.value}'),
                playlist: controller.playlist,
                active: active,
                muted: false,
                onLongPressSettings: Get.find<RootController>().openDrawer,
                onBoostChanged: (b) =>
                    Get.find<RootController>().setBoostActive(b),
                onTap: Get.find<RootController>().hideUiImmediately,
                onLoadMore: () {
                  final typeId = controller.tabs.value[controller.tabIndex.value]['typeId'] as int;
                  controller.loadMore(typeId);
                },
              );
            }),
          ),
          // 顶部 Tab 悬浮在视频上层（玻璃折射视频内容），宽度约一半并居中。
          Positioned(
            top: chromeCenter - 20,
            left: 0,
            right: 0,
            child: Center(
              child: Obx(() {
                final tabList = controller.tabs.value;
                final selected = controller.tabIndex.value.clamp(
                  0,
                  tabList.isEmpty ? 0 : tabList.length - 1,
                );
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.5,
                  ),
                  child: GlassTabBar.inline(
                    // Tab 集合由分类接口驱动（电报/Ai视频）
                    tabs: [
                      for (final t in tabList)
                        GlassTab(label: t['label'] as String),
                    ],
                    selectedIndex: selected,
                    onTabSelected: controller.changeTab,
                    barHeight: 40,
                    labelFontSize: 13,
                    iconLabelSpacing: 0,
                    selectedLabelColor: AppColors.primary,
                    unselectedLabelColor: Colors.white.withValues(alpha: 0.85),
                    textStyle: const TextStyle(
                      decoration: TextDecoration.none,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                    indicatorColor: Colors.black.withValues(alpha: 0.15),
                    settings: const LiquidGlassSettings(
                      glassColor: Color.fromRGBO(255, 255, 255, 0.08),
                      thickness: 30,
                      blur: 3,
                      chromaticAberration: 0.01,
                      lightAngle: GlassDefaults.lightAngle,
                      lightIntensity: 0.5,
                      ambientStrength: 0,
                      refractiveIndex: 1.2,
                      saturation: 1.2,
                      specularSharpness: GlassSpecularSharpness.medium,
                    ),
                  ),
                );
              }),
            ),
          ),
          // 右上角：Grid/列表视图切换按钮
          Positioned(
            top: chromeCenter - 22,
            right: 12,
            child: Obx(() => _ViewToggleButton(
                  isGrid: controller.showGridView.value,
                  onTap: controller.toggleViewMode,
                )),
          ),
          // 横屏时右上角"退出横屏"按钮：与顶部 Tab 同处一行
          if (isLandscape)
            Positioned(
              top: chromeCenter - 22,
              right: 64,
              child: ExitFullscreenButton(
                onTap: () => AppVideoPlayer.toggleOrientation(context),
              ),
            ),
        ],
      ),
    );
  }

  /// 点击 Grid 视图中的某个视频 → 进入播放页
  void _playVideo(BuildContext context, int index) {
    final items = controller.playlist;
    if (items.isEmpty || index < 0 || index >= items.length) return;
    Get.toNamed(
      '/playlist',
      arguments: {'items': items, 'title': '短剧', 'index': index},
    );
  }
}

/// Grid/列表视图切换按钮：玻璃胶囊样式
class _ViewToggleButton extends StatelessWidget {
  const _ViewToggleButton({required this.isGrid, required this.onTap});

  final bool isGrid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 0.5,
              ),
            ),
            child: Icon(
              isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}
