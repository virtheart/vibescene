import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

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
                onIndexChanged: (i) => controller.videoIndex.value = i,
              ),
            ),
          ),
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
