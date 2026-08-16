import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_constants.dart';
import '../core/mock_video_data.dart';
import '../modules/root/playback_settings_controller.dart';
import 'app_video_player.dart';
import 'video_overlay_layer.dart';

/// 纵向翻页视频信息流（抖音 / 快手式）：
/// - [PageView] 纵向滑动翻页：跟手滑动 + 松手吸附动画（含鼠标滚轮翻页）；
///   双指落下瞬间冻结翻页（只允许缩放），手指回落后吸附回当前页
/// - 每页一个 [AppVideoPlayer]：当前页播放，相邻页（上下各一，
///   allowImplicitScrolling 缓存窗口）提前初始化、首帧静止待滑 → 滑到即播
/// - 每页内嵌底部覆盖层（信息栏 + 操作栏）：随视频一起滑走 / 滑入
/// - 播完自动动画翻下一页（末集回绕到第一集）
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停当前页，回来继续
class VideoFeed extends StatefulWidget {
  const VideoFeed({
    super.key,
    required this.playlist,
    this.active = true,
    this.muted = true,
    this.onLongPressSettings,
    this.onIndexChanged,
  });

  /// assets 中的视频路径列表，按顺序纵向排列
  final List<String> playlist;

  /// 页面是否激活（激活才播放当前页，失焦暂停）
  final bool active;

  /// 是否静音播放
  final bool muted;

  /// 长按视频 0.5 秒回调（弹出播放设置抽屉）
  final VoidCallback? onLongPressSettings;

  /// 当前页索引变化回调（翻页时触发，驱动外层信息联动）
  final ValueChanged<int>? onIndexChanged;

  @override
  State<VideoFeed> createState() => _VideoFeedState();
}

class _VideoFeedState extends State<VideoFeed> {
  final PageController _pageController = PageController();
  int _current = 0;

  /// 防止"播放完成"重复触发翻页（翻页完成由 onPageChanged 复位）
  bool _advancing = false;

  // ── 多指冻结：双指落下即冻结翻页，只允许缩放 ──
  /// 当前按下的指针数
  int _pointerCount = 0;

  /// 是否处于多指冻结中（双指期间翻页被冻结，回落单指后吸附回当前页）
  bool _frozen = false;

  @override
  void didUpdateWidget(covariant VideoFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 播放列表变化（如 Theater 切换 真人剧/漫剧）：回到第一集
    if (widget.playlist != oldWidget.playlist) {
      _current = 0;
      _advancing = false;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      } else {
        widget.onIndexChanged?.call(0);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    _advancing = false;
    setState(() => _current = index);
    widget.onIndexChanged?.call(index);
  }

  /// 当前页播完：动画翻到下一页；末集直接回绕到第一集
  void _onItemFinished(int index) {
    // 多指冻结期间（缩放中）不自动翻页
    if (_frozen) return;
    if (_advancing || index != _current || !widget.active) return;
    if (widget.playlist.length <= 1) return;
    _advancing = true;
    if (index + 1 < widget.playlist.length) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  // ── 多指冻结：双指落下即冻结翻页，只允许缩放 ──────────────────

  /// 第二根手指落下：立刻冻结 PageView 滚动（终止进行中的翻页拖动）。
  /// hold 把当前滚动活动替换为按住不动 → 手指后续移动不再带动翻页；
  /// 覆盖"先单指拖出翻页、再落第二指"的场景（此时翻页手势已获胜，
  /// 无法被竞技场拒绝，只能强制冻结）
  void _freezeScroll() {
    _frozen = true;
    if (_pageController.hasClients &&
        _pageController.position.hasContentDimensions) {
      _pageController.position.hold(() {});
    }
  }

  /// 手指回落到单指以内：吸附回当前页（冻结期间页面可能停在半途）
  void _unfreezeScroll() {
    _frozen = false;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        _current,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointerCount++;
    if (_pointerCount >= 2 && !_frozen) _freezeScroll();
  }

  void _decreasePointer() {
    if (_pointerCount > 0) _pointerCount--;
    if (_pointerCount < 2 && _frozen) _unfreezeScroll();
  }

  void _onPointerUp(PointerUpEvent event) => _decreasePointer();

  void _onPointerCancel(PointerCancelEvent event) => _decreasePointer();

  @override
  Widget build(BuildContext context) {
    return Listener(
      // 多指冻结层：第二指落下瞬间冻结翻页（只允许缩放），
      // 手指回落后吸附回当前页 → 单指滑动才是翻页
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        // 预构建当前页 ±1：相邻视频提前初始化，滑到即播
        allowImplicitScrolling: true,
        itemCount: widget.playlist.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) {
          final assetPath = widget.playlist[index];
          return _FeedPage(
            key: ValueKey('${assetPath}_$index'),
            assetPath: assetPath,
            playlist: widget.playlist,
            active: widget.active && index == _current,
            muted: widget.muted,
            onLongPressSettings: widget.onLongPressSettings,
            onFinished: () => _onItemFinished(index),
          );
        },
      ),
    );
  }
}

/// 信息流单页：视频铺满 + 底部覆盖层（随页面一起滑动）
class _FeedPage extends StatelessWidget {
  const _FeedPage({
    super.key,
    required this.assetPath,
    required this.playlist,
    required this.active,
    required this.muted,
    this.onLongPressSettings,
    this.onFinished,
  });

  final String assetPath;
  final List<String> playlist;
  final bool active;
  final bool muted;
  final VoidCallback? onLongPressSettings;
  final VoidCallback? onFinished;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: AppVideoPlayer(
            assetPath: assetPath,
            active: active,
            muted: muted,
            onLongPressSettings: onLongPressSettings,
            onFinished: onFinished,
          ),
        ),
        // 底部覆盖层：左信息栏（占满剩余）+ 右操作栏（图标宽度）。
        // bottom 36：整体位于 32px 底部感应条上方，点击感应区不误触内容；
        // "始终显示底部导航栏"开启时上移到导航栏上边缘上方留白处避让。
        Obx(() {
          final alwaysNav =
              Get.find<PlaybackSettingsController>().alwaysShowNavBar.value;
          return Positioned(
            left: 16,
            right: 12,
            bottom: alwaysNav
                ? AppConstants.navBarTopInset + AppConstants.navBarContentGap
                : 36,
            child: VideoOverlayLayer(
              meta: MockVideoData.forAsset(assetPath),
              playlistMetas: MockVideoData.metas(playlist),
            ),
          );
        }),
      ],
    );
  }
}
