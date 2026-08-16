import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/app_assets.dart';
import '../../widgets/app_video_player.dart';
import 'home_controller.dart';

/// Home 页面：播放演示视频
class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      // 视频播放：深空黑沉浸背景
      body: AppVideoPlayer(
        assetPath: AppAssets.demoVideo,
        muted: false, // 首页独立播放，保留声音
      ),
    );
  }
}
