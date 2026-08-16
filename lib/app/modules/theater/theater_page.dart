import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/mock_video_data.dart';
import '../../widgets/app_video_player.dart';
import '../../widgets/video_overlay_layer.dart';
import '../root/playback_settings_controller.dart';
import '../root/root_controller.dart';
import 'theater_controller.dart';

/// Theater 短剧页面：
/// - 视频铺满全屏（含声音），顶部液态玻璃 Tab（真人剧 / 漫剧）悬浮视频上层，
///   宽度约屏宽一半并居中，玻璃质感与底部导航栏一致（LiquidGlassSettings）
/// - 底部视频覆盖层：左信息栏（题材标签第一行+完整剧集卡）+ 右操作栏
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
class TheaterPage extends GetView<TheaterController> {
  const TheaterPage({super.key, this.active = true});

  /// 页面是否激活（激活播放，失焦暂停）
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          // 短剧视频铺满全屏（含声音）
          Positioned.fill(
            child: Obx(
              () => AppVideoPlayer(
                key: ValueKey('theater_${controller.tabIndex.value}'),
                playlist: controller.playlist,
                active: active,
                muted: false,
                // 长按视频 1 秒弹出播放设置抽屉
                onLongPressSettings: Get.find<RootController>().openDrawer,
                onIndexChanged: (i) => controller.videoIndex.value = i,
              ),
            ),
          ),
          // 底部覆盖层：左信息栏（占满剩余）+ 右操作栏（图标宽度）。
          // bottom 36：整体位于 32px 底部感应条上方，点击感应区不误触内容；
          // "始终显示底部导航栏"开启时上移到导航栏上边缘上方留白处避让。
          Obx(() {
            final alwaysNav =
                Get.find<PlaybackSettingsController>().alwaysShowNavBar.value;
            return Positioned(
              left: 16,
              right: 12,
              bottom: alwaysNav
                  ? AppConstants.navBarTopInset + AppConstants.navBarContentGap
                  : 36,
              child: VideoOverlayLayer(
                meta: MockVideoData.forAsset(
                  controller.playlist[controller.videoIndex.value],
                ),
                playlistMetas: MockVideoData.metas(controller.playlist),
              ),
            );
          }),
          // 顶部 Tab 悬浮在视频上层（玻璃折射视频内容），宽度约一半并居中。
          // top 28 + 顶部安全区：桌面端 padding=0 保持 28；移动端避让状态栏/刘海
          Positioned(
            top: 28 + MediaQuery.paddingOf(context).top,
            left: 0,
            right: 0,
            child: Center(
              child: Obx(
                () => ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.5,
                  ),
                  child: GlassTabBar.inline(
                    tabs: const [
                      GlassTab(label: '真人剧'),
                      GlassTab(label: '漫剧'),
                    ],
                    selectedIndex: controller.tabIndex.value,
                    onTabSelected: controller.changeTab,
                    barHeight: 40,
                    labelFontSize: 13,
                    iconLabelSpacing: 0,
                    // 深色视频背景：白色文字
                    selectedLabelColor: Colors.white,
                    unselectedLabelColor:
                        Colors.white.withValues(alpha: 0.85),
                    textStyle: const TextStyle(
                      decoration: TextDecoration.none,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                    indicatorColor: Colors.white.withValues(alpha: 0.18),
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
        ],
      ),
    );
  }
}
