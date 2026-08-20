import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_video_player.dart';
import '../../widgets/video_feed.dart';
import '../root/root_controller.dart';
import 'theater_controller.dart';

/// Theater 短剧页面：
/// - 纵向翻页视频信息流铺满全屏（含声音），每页内嵌底部覆盖层
///   （左信息栏 + 右操作栏），随视频一起滑动
/// - 顶部液态玻璃 Tab（真人剧 / 漫剧）悬浮视频上层，宽度约屏宽一半并居中，
///   玻璃质感与底部导航栏一致（LiquidGlassSettings）
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
class TheaterPage extends GetView<TheaterController> {
  const TheaterPage({super.key, this.active = true});

  /// 页面是否激活（激活播放，失焦暂停）
  final bool active;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width >= size.height;
    // 顶部 chrome（居中 Tab / 右侧退出横屏）统一垂直对齐到同一中心线：
    // 桌面端距安全区 48（与首页一致）；移动端收紧到 24，避免状态栏较高时
    // Tab 与顶部安全区之间留出过多空白。
    final topSafe = MediaQuery.of(context).padding.top;
    final chromeCenter = topSafe + (AppConstants.isDesktop ? 48.0 : 24.0);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          // 短剧视频信息流铺满全屏（含声音）；切换 Tab 换列表整体重建
          Positioned.fill(
            child: Obx(
              () => VideoFeed(
                key: ValueKey('theater_${controller.tabIndex.value}'),
                playlist: controller.playlist,
                active: active,
                muted: false,
                // 长按视频 0.5 秒弹出播放设置抽屉
                onLongPressSettings: Get.find<RootController>().openDrawer,
                // 倍速快进状态 → 根层隐藏/恢复 UI；单击 → 隐藏 UI
                onBoostChanged: (b) =>
                    Get.find<RootController>().setBoostActive(b),
                onTap: Get.find<RootController>().hideUiImmediately,
              ),
            ),
          ),
          // 顶部 Tab 悬浮在视频上层（玻璃折射视频内容），宽度约一半并居中。
          Positioned(
            top: chromeCenter - 20,
            left: 0,
            right: 0,
            child: Center(
              child: Obx(
                () => ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.5,
                  ),
                  child: GlassTabBar.inline(
                    // Tab 集合由分类接口驱动（电报/Ai视频）
                    tabs: [
                      for (final t in controller.tabs.value)
                        GlassTab(label: t['label'] as String),
                    ],
                    selectedIndex: controller.tabIndex.value,
                    onTabSelected: controller.changeTab,
                    barHeight: 40,
                    labelFontSize: 13,
                    iconLabelSpacing: 0,
                    // 与首页顶部 Tab、底部导航栏保持同一设计语言：
                    // 选中标签用品牌主色、未选中半透明白；选中指示条用中性灰
                    // 玻璃胶囊（与底部导航栏 showIndicator 同款）。
                    selectedLabelColor: AppColors.primary,
                    unselectedLabelColor: Colors.white.withValues(alpha: 0.85),
                    textStyle: const TextStyle(
                      decoration: TextDecoration.none,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                    indicatorColor: Colors.black.withValues(alpha: 0.15),
                    // 液态玻璃质感：与底部导航栏同款参数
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
                ),
              ),
            ),
          ),
          // 横屏时右上角"退出横屏"按钮：与顶部 Tab 同处一行（垂直居中对齐
          // chromeCenter），常驻显示，随时可退回竖屏。修复：此前该按钮仅在
          // 首页保留、短剧页被遗漏，这里补回。
          if (isLandscape)
            Positioned(
              top: chromeCenter - 22,
              right: 12,
              child: ExitFullscreenButton(
                onTap: () => AppVideoPlayer.toggleOrientation(context),
              ),
            ),
        ],
      ),
    );
  }
}
