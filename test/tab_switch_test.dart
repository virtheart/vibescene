// 验证首页顶部 GlassTabBar 点击是否真实触发 onTabSelected（驱动 tabIndex 变化），
// 且切换 Tab 时播放列表内容确实随之改变（确保“切换”在内容层面可见）。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/modules/home/home_controller.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  setUpAll(() {
    VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('点击顶部 Tab 切换应触发 onTabSelected 改变 tabIndex', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final HomeController home = Get.find<HomeController>();
    // 默认推荐（index 2）
    expect(home.tabIndex.value, 2);

    // 点“关注”（index 0）
    final finder = find.text('关注');
    expect(finder, findsOneWidget, reason: '应找到“关注”Tab');
    await tester.tap(finder);
    await tester.pumpAndSettle();

    // 期望 tabIndex 变为 0
    expect(home.tabIndex.value, 0, reason: '点击“关注”后 tabIndex 应变为 0');
  });

  testWidgets('三个 Tab 的播放列表内容应当互不相同（切换有可见内容变化）', (WidgetTester tester) async {
    final home = HomeController();
    // 不依赖 Get 树，仅验证 getter 逻辑
    home.tabIndex.value = 2;
    final recommend = List<String>.of(home.tabPlaylist);
    home.tabIndex.value = 0;
    final follow = List<String>.of(home.tabPlaylist);
    home.tabIndex.value = 1;
    final nearby = List<String>.of(home.tabPlaylist);

    expect(recommend, isNotEmpty);
    expect(follow, isNot(equals(recommend)), reason: '“关注”应与“推荐”顺序不同');
    expect(nearby, isNot(equals(recommend)), reason: '“同城”应与“推荐”顺序不同');
    expect(nearby, isNot(equals(follow)), reason: '“同城”应与“关注”顺序不同');
  });
}
