// Root 页面交互测试（hover 驱动 UI 显隐）：
// 1. 标题栏 / 底部导航栏默认隐藏；
// 2. 鼠标移入底部感应区悬停 1 秒 → 显示；
// 3. 鼠标移出 6 秒后 → 隐藏；
// 4. 点击导航栏 tab（控件操作）保持显示。
// 页面状态保留由 IndexedStack 机制保证（切换时页面不销毁）。
//
// 控制器由 RootBinding 在路由进入时自动注册，测试无需手动 Get.put。

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/data/video_repository.dart';
import 'package:vibescene/app/modules/auth/auth_controller.dart';
import 'package:vibescene/app/modules/root/root_controller.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  setUp(() {
    Get.reset();
    // 模拟已登录并注入本地视频替身，脱离网络构建信息流
    TokenCache.token = 'test-token';
    SharedPreferences.setMockInitialValues({});
    Get.put<VideoRepository>(MockVideoRepository());
    VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  tearDown(() {
    TokenCache.token = '';
  });

  testWidgets('底部感应区悬停 1 秒显示 UI，移出 6 秒隐藏', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();

    // 1. 初始状态：UI 隐藏
    expect(root.uiVisible.value, false);

    // 2. 鼠标移入底部感应区：未满 0.5 秒不显示
    final hoverGesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await hoverGesture.addPointer(location: const Offset(200, 580));
    addTearDown(hoverGesture.removePointer);
    await tester.pump(const Duration(milliseconds: 300));
    expect(root.uiVisible.value, false);

    // 3. 悬停满 0.5 秒 → 显示
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);

    // 4. 鼠标移出（移到中部），6 秒后隐藏
    await hoverGesture.moveBy(const Offset(200, -280));
    await tester.pump();
    expect(root.uiVisible.value, true);
    await tester.pump(const Duration(seconds: 6));
    expect(root.uiVisible.value, false);
    await tester.pumpAndSettle();
  });

  testWidgets('点击控件不隐藏 UI（导航栏 tab 切换）', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final RootController root = Get.find<RootController>();

    // hover 底部感应区 1 秒显示 UI
    final hoverGesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await hoverGesture.addPointer(location: const Offset(200, 580));
    addTearDown(hoverGesture.removePointer);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(root.uiVisible.value, true);

    // 点击导航栏 tab：切换页面且保持显示
    // （导航栏本体在感应区上方，鼠标停留在导航栏上不会触发 onExit）
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(root.currentIndex.value, 2);
    expect(root.uiVisible.value, true);
  });
}
