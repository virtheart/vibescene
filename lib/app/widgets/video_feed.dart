import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_constants.dart';
import '../data/models.dart';
import '../modules/root/network_controller.dart';
import '../modules/root/playback_settings_controller.dart';
import '../modules/root/root_controller.dart';
import 'app_video_player.dart';
import 'video_overlay_layer.dart';

/// 纵向翻页视频信息流（抖音 / 快手式，首尾循环）：
/// - [PageView] 纵向滑动翻页：跟手滑动 + 松手吸附动画；
///   支持触摸拖动、鼠标拖拽（dragDevices 加入 mouse）与鼠标滚轮（每格翻一页）
/// - **首尾循环**：首尾各补一页副本（index 0 = 最后一集，index n+1 = 第一集），
///   滑到补页时无感跳回真实对应页 → 手动滑动 / 滚轮 / 自动连播都能循环回开头
/// - 每页一个 [AppVideoPlayer]：当前页播放，相邻页提前初始化 → 滑到即播
/// - 每页内嵌底部覆盖层（信息栏 + 操作栏）：随视频一起滑走 / 滑入
/// - 播完自动动画翻下一页（最后一集自动回绕到第一集）
/// - [active] 由根页面控制：离开页面 / 搜索覆盖时暂停当前页，回来继续
class VideoFeed extends StatefulWidget {
  const VideoFeed({
    super.key,
    required this.playlist,
    this.active = true,
    this.muted = true,
    this.initialIndex = 0,
    this.onLongPressSettings,
    this.onBoostChanged,
    this.onTap,
    this.onLoadMore,
  });

  /// 播放列表（[VideoItem]），按顺序纵向排列
  final List<VideoItem> playlist;

  /// 初始播放哪条（0 起；超出范围自动收敛到边界）— 供收藏夹/点赞"点哪看哪个"用
  final int initialIndex;

  /// 页面是否激活（激活才播放当前页，失焦暂停）
  final bool active;

  /// 是否静音播放
  final bool muted;

  /// 长按视频 0.5 秒回调（弹出播放设置抽屉）
  final VoidCallback? onLongPressSettings;

  /// 倍速快进状态回调（透传给播放器，供根层隐藏/恢复 UI）
  final ValueChanged<bool>? onBoostChanged;

  /// 单击视频回调（透传给播放器，供根层隐藏 UI）
  final VoidCallback? onTap;

  /// 播放到最后几个时触发加载更多
  final VoidCallback? onLoadMore;

  @override
  State<VideoFeed> createState() => _VideoFeedState();
}

class _VideoFeedState extends State<VideoFeed> {
  late final PageController _pageController;

  /// 当前页索引：1..n 为真实页，0 与 n+1 为循环补页
  int _currentPage = 1;

  /// 防止"播放完成"重复触发翻页（动画结束 / 页面切换时复位）
  bool _advancing = false;

  /// 待补翻的页索引：播完瞬间页面失活，恢复激活后补翻
  /// （否则播放器"已播完"标记已置位，永远不再触发）
  int? _pendingAdvancePage;

  /// 上次滚轮翻页时间：节流用，0.65 秒内的连续滚动只算一次
  DateTime? _lastWheelAt;

  /// 上次触发加载更多时的列表长度（用于判断是否已加载新数据）
  int _lastLoadMoreLength = 0;

  /// 真实视频数量
  int get _n => widget.playlist.length;

  /// 虚拟页 → 真实视频索引（0=最后一集副本，1..n=真实，n+1=第一集副本）
  int _realIndex(int page) => _n == 0 ? 0 : (page - 1 + _n) % _n;

  @override
  void initState() {
    super.initState();
    // 初始页 = 1 + initialIndex（收敛到合法范围）
    final n = widget.playlist.length;
    _currentPage = n == 0 ? 1 : 1 + widget.initialIndex.clamp(0, n - 1);
    _pageController = PageController(initialPage: _currentPage);
  }

  @override
  void didUpdateWidget(covariant VideoFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 播放列表变化：只在列表完全替换时回到第一集（如切换 Tab），
    // 如果只是追加数据（loadMore），则保持当前播放位置不变。
    if (widget.playlist != oldWidget.playlist) {
      // 判断是否只是追加：旧列表是新列表的前缀
      final isAppend = widget.playlist.length > oldWidget.playlist.length &&
          widget.playlist.sublist(0, oldWidget.playlist.length) ==
              oldWidget.playlist;
      if (!isAppend) {
        _currentPage = 1;
        _advancing = false;
        _pendingAdvancePage = null;
        _lastLoadMoreLength = 0;
        if (_pageController.hasClients) {
          _pageController.jumpToPage(1);
        }
      }
    }
    // 恢复激活：补翻被阻塞的自动连播
    if (widget.active && !oldWidget.active) {
      _flushPendingAdvance();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int page) {
    final n = _n;
    if (n <= 0) return;
    // 滑到首/尾补页 → 无感跳回真实对应页（实现首尾循环）
    if (page == 0) {
      _recenterTo(n);
      return;
    }
    if (page == n + 1) {
      _recenterTo(1);
      return;
    }
    _advancing = false;
    _pendingAdvancePage = null;
    setState(() => _currentPage = page);

    // 滑动到接近末尾时，触发加载更多
    // 使用 _lastLoadMoreLength 判断，避免 loadMore 追加数据后条件变化导致无法触发
    final realIdx = _realIndex(page);
    if (_lastLoadMoreLength > 0 &&
        realIdx >= _lastLoadMoreLength - 3 &&
        widget.onLoadMore != null) {
      _lastLoadMoreLength = n;
      widget.onLoadMore!();
    } else if (_lastLoadMoreLength == 0 && realIdx >= n - 3 && widget.onLoadMore != null) {
      // 首次加载
      _lastLoadMoreLength = n;
      widget.onLoadMore!();
    }
  }

  /// 跳回真实页（postFrame 延迟，避免在 onPageChanged 内同步 jump 递归）
  void _recenterTo(int target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _pageController.jumpToPage(target);
      }
    });
  }

  /// 当前页播完：动画翻到下一页；最后一集经补页回绕到第一集
  void _onItemFinished(int page) {
    if (_advancing || page != _currentPage) return;
    if (_n <= 0) return;
    // 播放到最后几个时，触发加载更多
    final realIdx = _realIndex(page);
    if (_lastLoadMoreLength > 0 &&
        realIdx >= _lastLoadMoreLength - 3 &&
        widget.onLoadMore != null) {
      _lastLoadMoreLength = _n;
      widget.onLoadMore!();
    } else if (_lastLoadMoreLength == 0 && realIdx >= _n - 3 && widget.onLoadMore != null) {
      // 首次加载
      _lastLoadMoreLength = _n;
      widget.onLoadMore!();
    }
    // 页面失活（离开页面 / 搜索覆盖）：翻页被阻塞，记下待翻
    if (!widget.active) {
      _pendingAdvancePage = page;
      return;
    }
    _advanceToNext();
  }

  /// 动画翻到下一页。
  /// [_advancing] 在翻页动画结束（无论完成还是被用户手势打断）时复位：
  /// 动画被中途打断且页面未切换时，onPageChanged 不会触发，
  /// 若不在此复位，[_advancing] 将永久卡死 → 自动连播失效。
  void _advanceToNext() {
    if (!_pageController.hasClients) return;
    _advancing = true;
    _pageController
        .nextPage(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (mounted) _advancing = false;
        });
  }

  /// 补翻被阻塞的自动连播（页面恢复激活时）。
  /// 守卫不满足时不消耗 [_pendingAdvancePage]，等待下次机会重试
  void _flushPendingAdvance() {
    final page = _pendingAdvancePage;
    if (page == null) return;
    if (!mounted || !widget.active || _advancing) return;
    if (page != _currentPage) return;
    _pendingAdvancePage = null;
    _advanceToNext();
  }

  /// 鼠标滚轮翻页：每格翻一页（首尾经补页循环）。
  /// 通过 [GestureBinding.pointerSignalResolver] 抢占滚轮处理权——
  /// 本 Listener 位于 Viewport 内（比 Scrollable 的原生滚轮监听更深），
  /// 先注册者胜，从而抑制 PageView 原生的连续滚轮平移，仅这里接管。
  /// 节流防抖：距上次滚轮翻页不足 0.65 秒的滚动被忽略，
  /// 避免用户突然连续滚动很多次导致不断切换到下一个。
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0 || _n <= 0 || !_pageController.hasClients) return;
    // 始终注册（抢占原生滚轮处理权），节流逻辑放在回调里；
    // 若此处因节流直接 return，原生 Scrollable 会拿到处理权并自行滚动。
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _handleWheelScroll(dy > 0);
    });
  }

  void _handleWheelScroll(bool forward) {
    final now = DateTime.now();
    if (_lastWheelAt != null &&
        now.difference(_lastWheelAt!) < const Duration(milliseconds: 650)) {
      return;
    }
    _lastWheelAt = now;
    // 以当前实际页（动画中也变化）为基准 ±1，快速连续滚动也能逐格累积
    final current = _pageController.page ?? _currentPage.toDouble();
    final target = (forward ? current + 1 : current - 1)
        .round()
        .clamp(0, _n + 1)
        .toInt();
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 空列表：显示占位（暂无内容），避免整页黑屏
    if (_n == 0) {
      return const ColoredBox(
        color: Color(0xFF0B0E1A),
        child: Center(
          child: Text(
            '暂无内容',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 15,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    return ScrollConfiguration(
      behavior: const _FeedScrollBehavior(),
      child: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        // 预构建当前页 ±1：相邻视频提前初始化，滑到即播
        allowImplicitScrolling: true,
        itemCount: _n + 2,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, page) {
          final item = widget.playlist[_realIndex(page)];
          // 每页包一层 Listener 接管滚轮：位于 Viewport 内、比 Scrollable 更深，
          // 通过 PointerSignalResolver 抢占滚轮处理权，避免原生滚轮与自定义翻页
          // 双重触发；同时保留默认 PageScrollPhysics 使手指/鼠标拖拽正常翻页。
          return Listener(
            onPointerSignal: _onPointerSignal,
            child: _FeedPage(
              // key 用虚拟页索引：每页唯一，保证 PageView 复用语义正确
              key: ValueKey('$page'),
              item: item,
              playlist: widget.playlist,
              active: widget.active && page == _currentPage,
              // 整个信息流失活（切走业务页）时释放原生播放器，只保留索引；
              // 信息流内部翻页（相邻页预加载）保持控制器以实现滑到即播。
              disposeWhenInactive: !widget.active,
              muted: widget.muted,
              onLongPressSettings: widget.onLongPressSettings,
              onBoostChanged: widget.onBoostChanged,
              onTap: widget.onTap,
              onFinished: () => _onItemFinished(page),
            ),
          );
        },
      ),
    );
  }
}

/// 桌面端鼠标拖拽翻页：dragDevices 加入 mouse。
/// Flutter 默认 dragDevices 不含 mouse，故鼠标按住拖拽不滚动。
class _FeedScrollBehavior extends MaterialScrollBehavior {
  const _FeedScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

/// 信息流单页：视频铺满 + 底部覆盖层（随页面一起滑动）
class _FeedPage extends StatelessWidget {
  const _FeedPage({
    super.key,
    required this.item,
    required this.playlist,
    required this.active,
    required this.muted,
    this.disposeWhenInactive = false,
    this.onLongPressSettings,
    this.onBoostChanged,
    this.onTap,
    this.onFinished,
  });

  final VideoItem item;
  final List<VideoItem> playlist;
  final bool active;
  final bool muted;
  final bool disposeWhenInactive;
  final VoidCallback? onLongPressSettings;
  final ValueChanged<bool>? onBoostChanged;
  final VoidCallback? onTap;
  final VoidCallback? onFinished;

  @override
  Widget build(BuildContext context) {
    // 导航栏实时显隐 / 播放设置 / 网络信号：find 放在 build 顶层，
    // Obx 内层只读取 .value，避免每次重建重复查找。
    final settings = Get.find<PlaybackSettingsController>();
    final root = Get.find<RootController>();
    final network = Get.find<NetworkController>();
    return Stack(
      children: [
        // 播放设置 / 网络信号由外层 Obx 订阅，变化时重建 AppVideoPlayer，
        // 播放器自身不再直接 Get.find 任何全局控制器（可独立复用）。
        Positioned.fill(
          child: Obx(
            () => AppVideoPlayer(
              assetPath: item.source,
              active: active,
              muted: muted,
              disposeWhenInactive: disposeWhenInactive,
              speed: settings.speed.value,
              autoAdvance: settings.autoAdvance.value,
              fitMode: settings.fitMode.value,
              retryTick: network.reconnectTick.value,
              onLongPressSettings: onLongPressSettings,
              onBoostChanged: onBoostChanged,
              onTap: onTap,
              onFinished: onFinished,
            ),
          ),
        ),
        // 底部覆盖层：左信息栏（占满剩余）+ 右操作栏（图标宽度）。
        // 导航栏可见时上移至其上方留白处避让，隐藏时贴底（bottom 36）；
        // "始终显示"模式导航栏常驻→始终上移避让（稳定），
        // "自动显隐"模式导航栏滑入/滑出时覆盖层同步平滑上移/下落，
        // 两种模式表现一致、不再出现玻璃导航栏压住文案/分享按钮的跳动。
        // 过渡时长 250ms 与导航栏滑入滑出动画对齐，视觉连贯。
        Obx(() {
          final navVisible =
              (settings.alwaysShowNavBar.value || root.uiVisible.value) &&
              !root.drawerVisible.value;
          // 导航栏可见时上移到其上方留白处避让：在原有基础上额外增加 8px 间距，
          // 让左下角文案 / 右侧分享按钮与底部导航栏之间留出更舒服的距离，
          // 避免两者贴得太近（"稍微增加一点点"）。
          final bottom = navVisible
              ? AppConstants.navBarTopInset +
                    AppConstants.navBarContentGap +
                    8.0
              : 36.0;
          return AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            left: 16,
            right: 12,
            bottom: bottom,
            child: VideoOverlayLayer(
              item: item,
              playlist: playlist,
            ),
          );
        }),
      ],
    );
  }
}
