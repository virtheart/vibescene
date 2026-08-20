// 验证首页顶部 GlassTabBar 点击是否真实触发 onTabSelected（驱动 tabIndex 变化），
// 且分类加载后 Tab 内容正常展示（离线用 MockVideoRepository 本地视频）。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/data/video_repository.dart';
import 'package:vibescene/app/modules/auth/auth_controller.dart';
import 'package:vibescene/app/modules/home/home_controller.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  setUpAll(() {
    VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
  });

  setUp(() {
    Get.reset();
    // 模拟已登录并注入本地视频替身，脱离网络也能构建信息流
    TokenCache.token = 'test-token';
    SharedPreferences.setMockInitialValues({});
    Get.put<VideoRepository>(MockVideoRepository());
  });

  tearDown(() {
    TokenCache.token = '';
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('点击顶部 Tab 切换应触发 onTabSelected 改变 tabIndex', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final HomeController home = Get.find<HomeController>();
    // 默认第一个 Tab：抖音
    expect(home.tabIndex.value, 0);

    // 点“自下载”（index 1，GlassTab 文字可能渲染多份，取首个）
    final finder = find.text('自下载').first;
    expect(finder, findsWidgets, reason: '应找到“自下载”Tab');
    await tester.tap(finder);
    await tester.pumpAndSettle();

    // 期望 tabIndex 变为 1
    expect(home.tabIndex.value, 1, reason: '点击“自下载”后 tabIndex 应变为 1');
  });
}