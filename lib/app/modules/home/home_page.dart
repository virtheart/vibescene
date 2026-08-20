import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_video_player.dart';
import '../../widgets/video_feed.dart';
import '../root/root_controller.dart';
import 'home_controller.dart';

/// Home 页面：纵向翻页短视频信息流（抖音式跟手滑动切换）。
///
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
/// - 每页视频内嵌底部覆盖层（左信息栏 + 右操作栏），随视频一起滑动
/// - 顶部液态玻璃 Tab（关注 / 同城 / 推荐）悬浮视频上层，默认选中"推荐"
class HomePage extends GetView<HomeController> {
  const HomePage({super.key, this.active = true});

  /// 页面是否激活（激活播放，失焦暂停）
  final bool active;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width >= size.height;
    // 顶部 chrome（左侧菜单 / 居中 Tab / 右侧退出横屏）统一垂直对齐到同一中心线，
    // 三者高度不同（菜单/退出按钮 44、Tab 40）但视觉中心一致。
    // 桌面端中心线距安全区 48（与历史布局一致）；移动端收紧到 24，
    // 避免状态栏较高时菜单/Tab 与顶部安全区之间留出过多空白（多余间距）。
    final topSafe = MediaQuery.of(context).padding.top;
    final chromeCenter = topSafe + (AppConstants.isDesktop ? 48.0 : 24.0);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          // 视频信息流：深空黑沉浸背景；首页独立播放，保留声音。
          // playlist 绑定 tabIndex：切 Tab 时传入不同列表引用触发 [VideoFeed]
          // 重建并显示对应内容（key 同步变化以确保状态彻底重置、回到第一集）。
          Positioned.fill(
            child: Obx(
              () => VideoFeed(
                key: ValueKey<int>(controller.tabIndex.value),
                playlist: controller.tabPlaylist,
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
          // 顶部左侧菜单按钮：与居中 Tab、右侧退出横屏同处一行（垂直居中对齐
          // chromeCenter），作为首页固定悬浮层，不随 PageView 翻页上下移动。
          Positioned(
            top: chromeCenter - 22,
            left: 12,
            child: const MenuButton(),
          ),
          // 顶部 Tab 悬浮在视频上层（玻璃折射视频内容），宽度约屏宽一半并居中。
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
                    // Tab 集合由分类接口驱动（抖音/自下载/风景/录屏）
                    tabs: [
                      for (final t in controller.tabs.value)
                        GlassTab(label: t['label'] as String),
                    ],
                    selectedIndex: controller.tabIndex.value,
                    onTabSelected: controller.changeTab,
                    barHeight: 40,
                    labelFontSize: 13,
                    iconLabelSpacing: 0,
                    // 选中态：选中标签用品牌主色（戏浪蓝）、未选中半透明白，
                    // 与底部导航栏保持一致；选中指示条用中性灰玻璃胶囊
                    // （与底部导航栏 showIndicator 同款），而非独立蓝色背景。
                    selectedLabelColor: AppColors.primary,
                    unselectedLabelColor:
                        Colors.white.withValues(alpha: 0.85),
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
          // 横屏时右上角"退出横屏"按钮：与左侧菜单、顶部 Tab 同处一行
          // （垂直居中对齐 chromeCenter），作为首页固定控件常驻显示，
          // 不再依赖当前视频是否为横视频。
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
