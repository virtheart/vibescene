// AppVideoPlayer 独立性回归测试（Phase 2 解耦）：
// 1. 脱离 RootBinding / 任何 Get 全局控制器，仅用 MaterialApp 挂载也能正常初始化播放；
// 2. 播放倍速 / 连播等设置通过构造参数传入，参数变化时实时应用到原生播放器。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/widgets/app_video_player.dart';

import 'fake_video_player_platform.dart';

void main() {
  late FakeVideoPlayerPlatform platform;

  setUp(() {
    platform = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = platform;
  });

  testWidgets('AppVideoPlayer 可脱离全局控制器独立使用', (WidgetTester tester) async {
    // 不注册任何 Get 控制器，直接挂载播放器（普通 MaterialApp，无 GetMaterialApp）
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppVideoPlayer(assetPath: 'assets/videos/home_01.mp4'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 初始化完成且创建了播放器实例，未因 Get.find 缺失而抛异常
    expect(platform.created.length, greaterThanOrEqualTo(1));
  });

  testWidgets('播放设置经参数传入并在变化时应用', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppVideoPlayer(
            assetPath: 'assets/videos/home_01.mp4',
            speed: 1.0,
            autoAdvance: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final int playerId = platform.created.first;
    expect(platform.speeds[playerId], 1.0);

    // 重建为 2.0 倍速（同一位置 → 触发 didUpdateWidget → applySettings）
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppVideoPlayer(
            assetPath: 'assets/videos/home_01.mp4',
            speed: 2.0,
            autoAdvance: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(platform.speeds[playerId], 2.0, reason: '倍速变化应同步到原生播放器');
  });
}
