// 播放生命周期与交互回归测试：
// 1. 倍速快进（boost）锁定后切页 → 自动释放且不改动用户倍速设置；
// 2. 应用生命周期：后台暂停、恢复前台继续；
// 3. 信息流创建独立播放器实例（非全局共享同一个 VideoPlayerController）；
// 4. UI 显示期间顶部 Tab 仍可点击（全屏 opaque 拦截层已移除）。
//
// 控制器由 RootBinding 在路由进入时自动注册，测试无需手动 Get.put。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/data/video_repository.dart';
import 'package:vibescene/app/modules/auth/auth_controller.dart';
import 'package:vibescene/app/modules/home/home_controller.dart';
import 'package:vibescene/app/modules/root/playback_settings_controller.dart';
import 'package:vibescene/app/modules/root/root_controller.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  late FakeVideoPlayerPlatform platform;

  setUp(() {
    // 同一文件内多次 pumpWidget(MyApp)：清空 Get 全局注册，
    // 避免上一个用例遗留的控制器/导航状态导致重复 GlobalKey。
    Get.reset();
    // 模拟已登录（TokenCache 非空 → 初始页为主界面）并注入本地视频替身，
    // 使首页信息流离线也能创建播放器，便于回归播放/翻页逻辑。
    TokenCache.token = 'test-token';
    SharedPreferences.setMockInitialValues({});
    Get.put<VideoRepository>(MockVideoRepository());
    platform = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = platform;
  });

  tearDown(() {
    TokenCache.token = '';
  });

  testWidgets('锁定倍速后切页：释放 boost 且不改动用户倍速', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();
    final PlaybackSettingsController settings =
        Get.find<PlaybackSettingsController>();
    expect(root.boostActive.value, false);
    expect(settings.speed.value, 1.0);

    // 左侧 30% 长按 600ms 触发倍速快进
    final gesture = await tester.startGesture(const Offset(100, 400));
    await tester.pump(const Duration(milliseconds: 600));
    expect(root.boostActive.value, true);
    expect(settings.speed.value, 1.0, reason: '快进不应覆盖用户倍速设置');

    // 上滑超过阈值并松开 → 锁定 2.0x
    await gesture.moveBy(const Offset(0, -140));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(root.boostActive.value, true, reason: '锁定后仍处于快进状态');

    // 切换到短剧页：当前播放器失活 → 自动释放 boost
    root.changeIndex(1);
    await tester.pumpAndSettle();
    expect(root.boostActive.value, false, reason: '播放器失活应释放 boost');

    // 冲刷 6 秒自动隐藏计时器，避免测试结束时报 pending timer
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('应用生命周期：后台暂停、恢复前台继续', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();
    expect(root.appActive.value, true);

    root.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(root.appActive.value, false);

    root.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(root.appActive.value, true);
  });

  testWidgets('信息流创建独立播放器实例（非全局共享）', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // 首页多个视频 + PageView 预构建相邻页 → 至少创建 2 个播放器
    expect(platform.created.length, greaterThanOrEqualTo(2));
    // 每个实例 id 唯一，证明不是全局共享同一个 VideoPlayerController
    expect(platform.created.toSet().length, platform.created.length);
  });

  testWidgets('切走业务页后释放非当前页播放器（IndexedStack 不长期驻留解码器）', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();
    final List<int> homePlayerIds = List.of(platform.created);
    expect(homePlayerIds, isNotEmpty);

    // 切到短剧页：Home 信息流失活 → 释放其原生播放器，只保留索引
    root.changeIndex(1);
    await tester.pumpAndSettle();
    // fire-and-forget 的 controller.dispose() 异步链在真实事件循环中完成
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );

    for (final id in homePlayerIds) {
      expect(platform.disposed, contains(id), reason: 'Home 播放器 $id 应被释放');
    }
    // 短剧页创建了新的播放器
    expect(platform.created.length, greaterThan(homePlayerIds.length));

    // 冲刷 6 秒自动隐藏计时器，避免测试结束时报 pending timer
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('UI 显示时顶部 Tab 仍可点击（无全屏拦截层）', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();
    final HomeController home = Get.find<HomeController>();

    // 模拟控件操作：显示 UI
    root.handleControlTap();
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);

    // UI 显示期间点击首页顶部"自下载"Tab（GlassTab 会渲染多份文字，取首个即可）
    await tester.tap(find.text('自下载').first);
    await tester.pumpAndSettle();
    expect(home.tabIndex.value, 1);

    await tester.pump(const Duration(seconds: 6));
  });
}
