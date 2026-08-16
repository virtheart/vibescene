// Root 页面交互测试：
// 1. 标题栏 / 底部导航栏默认隐藏；
// 2. 点击内容区切换显示/隐藏（显示时点击立即隐藏，无需等待 6 秒）；
// 3. 点击控件（导航栏 tab）保持显示并重置自动隐藏计时；
// 4. 无操作超过 6 秒后 UI 自动隐藏。
// 页面状态保留由 IndexedStack 机制保证（切换时页面不销毁）。
//
// 控制器由 RootBinding 在路由进入时自动注册，测试无需手动 Get.put。

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/modules/root/root_controller.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  setUpAll(() {
    // 测试环境无原生播放器，注入假平台使视频组件正常初始化
    VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
  });

  testWidgets('点击内容区切换 UI 显示/隐藏，6 秒无操作自动隐藏',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();

    // 1. 初始状态：UI 隐藏
    expect(root.uiVisible.value, false);

    // 2. 点击内容区：显示
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);

    // 3. 再次点击内容区：立即隐藏（不等 6 秒）
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, false);

    // 4. 点击内容区显示后，6 秒无操作 → 自动隐藏
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);
    await tester.pump(const Duration(seconds: 6));
    expect(root.uiVisible.value, false);
    await tester.pumpAndSettle();
  });

  testWidgets('点击控件不隐藏 UI，并重置自动隐藏计时', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();

    // 点击内容区显示 UI
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);

    // 5 秒后点击导航栏 tab（控件操作：保持显示并重置计时）
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(root.currentIndex.value, 2);
    expect(root.uiVisible.value, true);

    // 再过 4 秒（未满重置后的 6 秒），UI 仍然显示
    await tester.pump(const Duration(seconds: 4));
    expect(root.uiVisible.value, true);

    // 满 6 秒后自动隐藏
    await tester.pump(const Duration(seconds: 2));
    expect(root.uiVisible.value, false);
    await tester.pumpAndSettle();
  });
}
