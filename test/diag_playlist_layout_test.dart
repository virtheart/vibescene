// 临时诊断测试：对比「首页信息流」与「grid 点击进入 /playlist 播放页」
// 的视频渲染区域，复现“视频跳到屏幕顶部、只显示一小部分”的问题。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:vibescene/app/data/video_repository.dart';
import 'package:vibescene/app/modules/auth/auth_controller.dart';
import 'package:vibescene/app/modules/home/home_controller.dart';
import 'package:vibescene/app/widgets/app_video_player.dart';
import 'package:vibescene/app/widgets/video_feed.dart';
import 'package:vibescene/app/widgets/video_grid.dart';
import 'package:vibescene/main.dart';

import 'fake_video_player_platform.dart';

void main() {
  setUpAll(() {
    VideoPlayerPlatform.instance = FakeVideoPlayerPlatform();
  });

  setUp(() {
    Get.reset();
    TokenCache.token = 'test-token';
    SharedPreferences.setMockInitialValues({});
    Get.put<VideoRepository>(MockVideoRepository());
  });

  tearDown(() {
    TokenCache.token = '';
  });

  testWidgets('诊断：grid 进入播放页的视频位置', (tester) async {
    // 手机竖屏逻辑尺寸 390x844
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    debugPrint(
      '[tree] VideoFeed=${find.byType(VideoFeed).evaluate().length} '
      'AppVideoPlayer=${find.byType(AppVideoPlayer).evaluate().length} '
      'GridView=${find.byType(GridView).evaluate().length}',
    );
    final emptyText = find.text('暂无内容');
    debugPrint('[tree] 暂无内容 found: ${emptyText.evaluate().length}');

    Rect appPlayerRect() {
      final box = tester.renderObject(find.byType(AppVideoPlayer).first)
          as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }

    // 1. 首页信息流（正常基准）
    debugPrint('[home-feed] AppVideoPlayer rect: ${appPlayerRect()}');

    // 2. 切到 grid 视图，点击第一个视频进入播放页
    final home = Get.find<HomeController>();
    home.toggleViewMode();
    await tester.pumpAndSettle();
    expect(find.byType(VideoGrid), findsOneWidget);

    // GridView 中心点可能落在列间距上，直接点第一个宫格中心 (14+87, 8+~120)
    await tester.tapAt(const Offset(100, 120));
    await tester.pumpAndSettle();

    debugPrint(
      '[after-tap] route=${Get.currentRoute} '
      'VideoFeed=${find.byType(VideoFeed).evaluate().length} '
      'AppVideoPlayer=${find.byType(AppVideoPlayer).evaluate().length}',
    );

    debugPrint('[playlist] AppVideoPlayer rect: ${appPlayerRect()}');

    // 诊断：VideoFeedPage 的 body Stack 收到的约束
    final stacks = find.byType(Stack).evaluate().map(
      (e) => e.findRenderObject() as RenderBox,
    );
    for (final s in stacks) {
      debugPrint('[playlist] Stack: size=${s.size} constraints=${s.constraints}');
    }

    // 视频页应当全屏
    expect(
      appPlayerRect(),
      const Rect.fromLTWH(0, 0, 390, 844),
      reason: 'playlist 页视频应铺满全屏',
    );
  });
}
