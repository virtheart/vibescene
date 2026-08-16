import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

import '../modules/root/playback_settings_controller.dart';

/// 可复用的本地视频播放组件：
/// - 按播放列表顺序播放 assets 视频（[playlist]），切换通过 [onIndexChanged] 通知
/// - 自动连续播放 / 倍速 / 画面填充模式（[PlaybackSettingsController]）
/// - 页面激活状态（[active]）：false 时暂停（离开页面 / 搜索覆盖），
///   恢复 true 时继续播放；初始化竞态有补暂停守卫，切页必停
/// - 手势交互（视频区域内）：
///   - 单击：暂停 / 继续播放（按下后移动超过阈值则不算单击）
///   - 长按 1 秒：弹出播放设置抽屉（[onLongPressSettings]，移动会取消）
///   - 按住上下拖动：切换上/下一个视频（每次按下最多触发一次）
///   - 鼠标滚轮上下：切换上/下一个视频（节流）
/// - 深空黑背景（沉浸式观影）
/// - 加载失败时显示占位（如资源缺失 / 无原生播放器环境）
class AppVideoPlayer extends StatefulWidget {
  const AppVideoPlayer({
    super.key,
    required this.playlist,
    this.active = true,
    this.muted = true,
    this.onLongPressSettings,
    this.onIndexChanged,
  });

  /// assets 中的视频路径列表，按顺序播放
  final List<String> playlist;

  /// 页面是否激活（激活才播放，失焦暂停）
  final bool active;

  /// 是否静音播放
  final bool muted;

  /// 长按 1 秒回调（弹出播放设置抽屉）
  final VoidCallback? onLongPressSettings;

  /// 当前播放索引变化回调（切换视频 / 拖动 / 滚轮切集时触发）
  final ValueChanged<int>? onIndexChanged;

  @override
  State<AppVideoPlayer> createState() => _AppVideoPlayerState();
}

class _AppVideoPlayerState extends State<AppVideoPlayer> {
  VideoPlayerController? _controller;
  int _index = 0;
  bool _failed = false;

  /// 防止"播放完成"监听重复触发切集
  bool _advancing = false;

  /// 初始化序号：每次 [_init] 递增，异步等待结束后校验，
  /// 防止旧初始化结果覆盖新一轮（快速切集 / 切页时序错乱）
  int _initSeq = 0;

  // ── 手势状态 ──
  Offset? _downPosition;
  Timer? _longPressTimer;
  bool _longPressFired = false;
  bool _switched = false;
  DateTime _lastScrollSwitch = DateTime.fromMillisecondsSinceEpoch(0);

  /// 单击暂停/播放中央反馈图标
  IconData? _feedbackIcon;
  bool _feedbackVisible = false;
  Timer? _feedbackTimer;

  /// 长按判定时长（1 秒）
  static const Duration _longPressDuration = Duration(seconds: 1);

  /// 移动超过该距离则取消单击与长按判定
  static const double _moveCancelDistance = 12;

  /// 垂直拖动切换视频的阈值
  static const double _dragSwitchDistance = 60;

  /// 滚轮切换节流间隔
  static const Duration _scrollThrottle = Duration(milliseconds: 250);

  PlaybackSettingsController get _settings =>
      Get.find<PlaybackSettingsController>();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant AppVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 播放列表变化（如 Theater 切换 真人剧/漫剧）：从第一个重新播
    if (widget.playlist != oldWidget.playlist) {
      _index = 0;
      _advancing = false;
      _failed = false;
      _init();
      return;
    }
    // 页面激活状态变化：失焦暂停 / 回来继续
    if (widget.active != oldWidget.active) {
      widget.active ? _resume() : _pause();
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _feedbackTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    // 序号守卫：标记本次初始化，等待结束后校验是否已被新一轮取代
    final seq = ++_initSeq;
    final old = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await old?.dispose();

    final path = widget.playlist[_index];
    final controller = VideoPlayerController.asset(path);
    try {
      // 初始化超时兜底：资源缺失 / 无原生播放器（如测试环境）时降级为占位
      await controller.initialize().timeout(const Duration(seconds: 3));
      // 竞态守卫：等待期间已切集 / 组件已卸载 → 丢弃本次结果
      if (seq != _initSeq || !mounted) {
        await controller.dispose();
        return;
      }
      // 自动连播关闭时单个循环；开启时靠完成监听切集
      await controller.setLooping(!_settings.autoAdvance.value);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.setPlaybackSpeed(_settings.speed.value);
      controller.addListener(_onVideoUpdate);
      // 新视频就绪，恢复可切集状态
      _advancing = false;
      if (widget.active) {
        await controller.play();
      }
      // 竞态守卫：播放等待期间已切集 → 丢弃本次结果
      if (seq != _initSeq) {
        await controller.dispose();
        return;
      }
      if (mounted) {
        setState(() => _controller = controller);
        // 竞态兜底：初始化/播放等待期间页面已失活 → 立即补暂停
        // （否则切页瞬间 _pause 拿到的还是 null，会漏暂停继续出声）
        if (!widget.active) {
          await controller.pause();
        }
        widget.onIndexChanged?.call(_index);
      } else {
        await controller.dispose();
      }
    } catch (_) {
      // 资源缺失或测试环境无原生播放器时降级为占位
      await controller.dispose();
      if (mounted && seq == _initSeq) setState(() => _failed = true);
    }
  }

  /// 视频状态监听：播完自动切下一个（仅自动连播开启时）
  void _onVideoUpdate() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!_settings.autoAdvance.value || _advancing) return;

    final duration = controller.value.duration;
    final position = controller.value.position;
    if (duration.inMilliseconds > 0 &&
        position.inMilliseconds >= duration.inMilliseconds - 40) {
      _advancing = true;
      _advance();
    }
  }

  void _advance() {
    _index = (_index + 1) % widget.playlist.length;
    _init();
  }

  void _next() {
    _advancing = true;
    _advance();
  }

  void _previous() {
    _advancing = true;
    _index = (_index - 1 + widget.playlist.length) % widget.playlist.length;
    _init();
  }

  void _pause() {
    final controller = _controller;
    // 无条件暂停：isPlaying 状态更新有延迟，依赖它判断会漏暂停
    if (controller != null && controller.value.isInitialized) {
      controller.pause();
    }
  }

  void _resume() {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      controller.play();
    }
  }

  /// 单击切换暂停/播放（带中央图标反馈）
  void _togglePlayPause() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
      _showFeedback(Icons.play_arrow_rounded);
    } else {
      controller.play();
      _showFeedback(Icons.pause_rounded);
    }
  }

  void _showFeedback(IconData icon) {
    _feedbackTimer?.cancel();
    setState(() {
      _feedbackIcon = icon;
      _feedbackVisible = true;
    });
    _feedbackTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _feedbackVisible = false);
    });
  }

  // ── 手势处理 ─────────────────────────────────────────────────

  void _onPointerDown(PointerDownEvent event) {
    _downPosition = event.position;
    _longPressFired = false;
    _switched = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(_longPressDuration, () {
      _longPressFired = true;
      widget.onLongPressSettings?.call();
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final down = _downPosition;
    if (down == null) return;
    final delta = event.position - down;

    // 移动超过阈值：取消长按与单击判定
    if (delta.distance > _moveCancelDistance) {
      _longPressTimer?.cancel();
    }

    // 垂直拖动切集：向上拖 → 下一个，向下拖 → 上一个（每次按下一次）
    if (!_switched && delta.dy.abs() > _dragSwitchDistance) {
      _switched = true;
      delta.dy < 0 ? _next() : _previous();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _longPressTimer?.cancel();
    final down = _downPosition;
    _downPosition = null;
    if (down == null) return;

    // 长按已触发 / 已切集 / 移动超阈值：不算单击
    if (_longPressFired || _switched) return;
    if ((event.position - down).distance > _moveCancelDistance) return;

    _togglePlayPause();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _longPressTimer?.cancel();
    _downPosition = null;
    _longPressFired = false;
    _switched = false;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    // 鼠标滚轮：向下滚 → 下一个，向上滚 → 上一个（节流）
    if (event is PointerScrollEvent) {
      if (event.scrollDelta.dy == 0) return;
      final now = DateTime.now();
      if (now.difference(_lastScrollSwitch) < _scrollThrottle) return;
      _lastScrollSwitch = now;
      event.scrollDelta.dy > 0 ? _next() : _previous();
    }
  }

  /// 倍速 / 连播设置变化时刷新播放器（由外层 Obx 驱动重建触发）
  void applySettings() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    controller.setPlaybackSpeed(_settings.speed.value);
    controller.setLooping(!_settings.autoAdvance.value);
  }

  @override
  Widget build(BuildContext context) {
    // 订阅全局播放设置：倍速/连播/画面填充变化实时应用
    return Obx(
      () {
        // 读取以建立依赖
        _settings.speed.value;
        _settings.autoAdvance.value;
        final fitMode = _settings.fitMode.value;
        // build 后应用副作用
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) applySettings();
        });
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          onPointerSignal: _onPointerSignal,
          child: _buildPlayer(fitMode),
        );
      },
    );
  }

  Widget _buildPlayer(PlaybackFit fitMode) {
    final controller = _controller;

    if (_failed || controller == null) {
      // 加载中 / 失败占位
      return ColoredBox(
        color: const Color(0xFF0B0E1A),
        child: Center(
          child: _failed
              ? const Icon(Icons.videocam_off_outlined,
                  color: Colors.white38, size: 40)
              : const CircularProgressIndicator(color: Colors.white38),
        ),
      );
    }

    return ColoredBox(
      color: const Color(0xFF0B0E1A),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 视频：contain 完整显示 / fill 放大裁剪充满屏幕
          FittedBox(
            fit: fitMode == PlaybackFit.fill
                ? BoxFit.cover
                : BoxFit.contain,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          // 单击暂停/播放中央反馈图标
          Center(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _feedbackVisible ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: Icon(
                  _feedbackIcon,
                  size: 64,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
