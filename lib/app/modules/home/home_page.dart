import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/app_assets.dart';
import '../../widgets/video_feed.dart';
import '../root/root_controller.dart';
import 'home_controller.dart';

/// Home 页面：纵向翻页短视频信息流（抖音式跟手滑动切换）。
///
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停，回来继续
/// - 每页视频内嵌底部覆盖层（左信息栏 + 右操作栏），随视频一起滑动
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
          // 视频信息流：深空黑沉浸背景；首页独立播放，保留声音
          Positioned.fill(
            child: VideoFeed(
              playlist: AppAssets.homeVideos,
              active: active,
              muted: false,
              // 长按视频 0.5 秒弹出播放设置抽屉
              onLongPressSettings: Get.find<RootController>().openDrawer,
              onIndexChanged: (i) => controller.videoIndex.value = i,
            ),
          ),
        ],
      ),
    );
  }
}
