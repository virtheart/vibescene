import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/app_assets.dart';
import '../../core/app_constants.dart';
import '../../core/mock_video_data.dart';
import '../../widgets/app_video_player.dart';
import '../../widgets/video_overlay_layer.dart';
import '../root/playback_settings_controller.dart';
import '../root/root_controller.dart';
import 'home_controller.dart';

/// Home 页面：播放第一批测试视频（短视频信息流）。
///
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
/// - 底部视频覆盖层：左信息栏 + 右操作栏同一层级左右布局
class HomePage extends GetView<HomeController> {
  const HomePage({super.key, this.active = true});

  /// 页面是否激活（激活播放，失焦暂停）
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          // 视频播放：深空黑沉浸背景；首页独立播放，保留声音
          Positioned.fill(
            child: AppVideoPlayer(
              playlist: AppAssets.homeVideos,
              active: active,
              muted: false,
              // 长按视频 1 秒弹出播放设置抽屉
              onLongPressSettings: Get.find<RootController>().openDrawer,
              onIndexChanged: (i) => controller.videoIndex.value = i,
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
                  AppAssets.homeVideos[controller.videoIndex.value],
                ),
                playlistMetas: MockVideoData.metas(AppAssets.homeVideos),
              ),
            );
          }),
        ],
      ),
    );
  }
}
