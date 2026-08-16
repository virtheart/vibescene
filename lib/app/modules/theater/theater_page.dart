import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/app_assets.dart';
import '../../widgets/app_video_player.dart';
import 'theater_controller.dart';

/// Theater 短视频页面：播放演示视频
class TheaterPage extends GetView<TheaterController> {
  const TheaterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      // 短视频信息流习惯：静音循环播放，深空黑沉浸背景
      body: AppVideoPlayer(
        assetPath: AppAssets.demoVideo,
        muted: true,
      ),
    );
  }
}
