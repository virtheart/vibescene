import 'dart:async';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

import '../core/theme/app_colors.dart';
import '../modules/root/playback_settings_controller.dart';
import '../modules/root/root_controller.dart';

/// 长按水平分区：左 30% / 中 40% / 右 30%（中 = 设置，左右 = 倍速快进）
enum _HoldZone { left, middle, right }

/// 长按倍速快进手势状态机
enum _BoostPhase {
  none, // 未加速
  holding, // 按住加速中（上滑锁定）
  armed, // 上滑已达标，松开即锁定
  locked, // 已锁定 2.0x
  unholding, // 已锁定后再长按：下滑解锁
  unarmed, // 下滑已达标，松开即解锁
}

/// 可复用的本地视频播放组件：
/// - 按播放列表顺序播放 assets 视频（[playlist]），切换通过 [onIndexChanged] 通知
/// - 自动连续播放 / 倍速 / 画面填充模式（[PlaybackSettingsController]）
/// - 页面激活状态（[active]）：false 时暂停（离开页面 / 搜索覆盖），
///   恢复 true 时继续播放；初始化竞态有补暂停守卫，切页必停
/// - 手势交互（视频区域内）：
///   - 单击：暂停 / 继续播放（按下后移动超过阈值则不算单击）
///   - 长按 1 秒：弹出播放设置抽屉（[onLongPressSettings]，移动会取消）
///   - 双指捏合：放大 / 缩小视频（只跟踪两指间距，不跟踪角度 → 禁止旋转）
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
    this.onScaleChanged,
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

  /// 缩放比例变化回调（双指缩放 / 切集还原时触发，
  /// 页面据此显示 / 隐藏"还原比例"按钮）
  final ValueChanged<double>? onScaleChanged;

  @override
  State<AppVideoPlayer> createState() => AppVideoPlayerState();
}

/// 播放器 State（公开：页面通过 GlobalKey 调用 [resetScale] 还原比例）
class AppVideoPlayerState extends State<AppVideoPlayer> {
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

  // ── 双指缩放状态 ──
  /// 当前按下的指针（key = pointer id），用于多指缩放
  final Map<int, Offset> _pointers = {};

  /// 是否处于双指缩放中
  bool _pinching = false;

  /// 进入缩放时两指间距（作为缩放基准）
  double _pinchStartDistance = 0;

  /// 进入缩放时的初始比例
  double _scaleAtPinchStart = 1.0;

  /// 当前缩放比例（1.0 = 原始比例）
  double _scale = 1.0;

  /// 当前缩放比例（1.0 = 原始比例）
  double get scale => _scale;

  // ── 长按倍速快进状态 ──
  /// 按下点的水平分区（长按分流：左右加速 / 中间设置）
  _HoldZone? _downZone;

  /// 倍速快进手势状态
  _BoostPhase _boostPhase = _BoostPhase.none;

  /// 加速前的播放倍速（取消 / 解锁时恢复）
  double _speedBeforeBoost = 1.0;

  /// 锁定 / 解锁需上滑（下滑）的最小距离
  static const double _boostArmDistance = 120;

  /// 单击暂停/播放中央反馈图标
  IconData? _feedbackIcon;
  bool _feedbackVisible = false;
  Timer? _feedbackTimer;

  /// 长按判定时长（0.5 秒：左右加速 / 中间设置）
  static const Duration _longPressDuration = Duration(milliseconds: 500);

  /// 移动超过该距离则取消单击与长按判定
  static const double _moveCancelDistance = 12;

  /// 垂直拖动切换视频的阈值
  static const double _dragSwitchDistance = 60;

  /// 双指缩放范围（缩小下限 / 放大上限）
  static const double minScale = 0.5;
  static const double maxScale = 4.0;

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
    // 切换视频 / 播放列表时还原缩放比例（新视频从原始比例开始）
    if (_scale != 1.0) {
      _scale = 1.0;
      widget.onScaleChanged?.call(1.0);
    }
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

  // ── 长按倍速快进 ─────────────────────────────────────────────

  /// 按下点所在水平分区（左 30% / 中 40% / 右 30%）
  _HoldZone _zoneOf(Offset globalPos) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) {
      return _HoldZone.middle;
    }
    final local = box.globalToLocal(globalPos);
    final ratio = local.dx / box.size.width;
    if (ratio < 0.3) return _HoldZone.left;
    if (ratio > 0.7) return _HoldZone.right;
    return _HoldZone.middle;
  }

  /// 长按左右侧：2.0 倍速加速；已锁定则进入"下滑解锁"模式
  void _startBoost() {
    if (_boostPhase == _BoostPhase.locked) {
      _boostPhase = _BoostPhase.unholding;
      HapticFeedback.lightImpact();
    } else {
      _speedBeforeBoost = _settings.speed.value;
      _settings.speed.value = 2.0;
      _boostPhase = _BoostPhase.holding;
      Get.find<RootController>().setBoostActive(true);
      HapticFeedback.lightImpact();
    }
    if (mounted) setState(() {});
  }

  /// 按住期间上滑 / 下滑更新锁定状态：达阈值切换提示文案并震动反馈
  void _updateBoost(Offset delta) {
    final upDist = -delta.dy;
    final downDist = delta.dy;
    switch (_boostPhase) {
      case _BoostPhase.holding:
        if (upDist >= _boostArmDistance) {
          setState(() => _boostPhase = _BoostPhase.armed);
          HapticFeedback.mediumImpact();
        }
        break;
      case _BoostPhase.armed:
        if (upDist < _boostArmDistance) {
          setState(() => _boostPhase = _BoostPhase.holding);
        }
        break;
      case _BoostPhase.unholding:
        if (downDist >= _boostArmDistance) {
          setState(() => _boostPhase = _BoostPhase.unarmed);
          HapticFeedback.mediumImpact();
        }
        break;
      case _BoostPhase.unarmed:
        if (downDist < _boostArmDistance) {
          setState(() => _boostPhase = _BoostPhase.unholding);
        }
        break;
      default:
        break;
    }
  }

  /// 松开手指：按当前状态 锁定 / 取消 / 解锁
  void _finishBoost() {
    switch (_boostPhase) {
      case _BoostPhase.armed:
        // 上滑达标并松开 → 锁定 2.0x
        _boostPhase = _BoostPhase.locked;
        HapticFeedback.heavyImpact();
        break;
      case _BoostPhase.holding:
        // 未达标松开 → 取消加速，恢复原倍速与 UI
        _cancelBoost();
        break;
      case _BoostPhase.unarmed:
        // 下滑达标并松开 → 解锁，恢复原倍速与 UI
        _settings.speed.value = _speedBeforeBoost;
        Get.find<RootController>().setBoostActive(false);
        _boostPhase = _BoostPhase.none;
        HapticFeedback.mediumImpact();
        break;
      case _BoostPhase.unholding:
        // 未达标松开 → 保持锁定
        _boostPhase = _BoostPhase.locked;
        break;
      default:
        break;
    }
    if (mounted) setState(() {});
  }

  /// 取消加速：恢复原倍速并恢复 UI
  void _cancelBoost() {
    _settings.speed.value = _speedBeforeBoost;
    Get.find<RootController>().setBoostActive(false);
    _boostPhase = _BoostPhase.none;
    if (mounted) setState(() {});
  }

  // ── 手势处理 ─────────────────────────────────────────────────

  /// 当前两指间距（不足两指返回 0）
  double _twoPointerDistance() {
    final positions = _pointers.values.toList();
    if (positions.length < 2) return 0;
    return (positions[0] - positions[1]).distance;
  }

  /// 手指抬起 / 取消后，若离开双指状态则结束缩放，
  /// 并禁止剩余指针触发单击 / 拖动切集
  void _endPinchIfNeeded() {
    if (_pinching && _pointers.length < 2) {
      _pinching = false;
      _pinchStartDistance = 0;
      _switched = true;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.position;
    // 第二根及以上手指按下 → 进入双指缩放：
    // 取消长按 / 拖动切集，仅跟踪两指间距（不跟踪角度 → 禁止旋转）
    if (_pointers.length >= 2) {
      // 倍速加速手势与双指缩放冲突：未锁定则取消加速，解锁中途回到锁定
      switch (_boostPhase) {
        case _BoostPhase.holding:
        case _BoostPhase.armed:
          _cancelBoost();
          break;
        case _BoostPhase.unholding:
        case _BoostPhase.unarmed:
          _boostPhase = _BoostPhase.locked;
          setState(() {});
          break;
        default:
          break;
      }
      if (!_pinching) {
        _pinching = true;
        _pinchStartDistance = _twoPointerDistance();
        _scaleAtPinchStart = _scale;
      }
      _longPressTimer?.cancel();
      _longPressFired = false;
      _switched = true;
      return;
    }
    _downPosition = event.position;
    _downZone = _zoneOf(event.position);
    _longPressFired = false;
    _switched = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(_longPressDuration, () {
      _longPressFired = true;
      // 左右 30% → 2.0 倍速快进；中间 40% → 播放设置抽屉
      final zone = _downZone ?? _HoldZone.middle;
      if (zone == _HoldZone.middle) {
        widget.onLongPressSettings?.call();
      } else {
        _startBoost();
      }
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    // 更新指针位置（缩放计算用）
    _pointers[event.pointer] = event.position;

    // 双指缩放：用两指间距相对初始间距的比例更新缩放
    if (_pinching && _pointers.length >= 2 && _pinchStartDistance > 0) {
      final dist = _twoPointerDistance();
      final next = (_scaleAtPinchStart * (dist / _pinchStartDistance))
          .clamp(minScale, maxScale);
      if (next != _scale) {
        setState(() => _scale = next);
        widget.onScaleChanged?.call(_scale);
      }
      return;
    }

    final down = _downPosition;
    if (down == null) return;
    final delta = event.position - down;

    // 移动超过阈值：取消长按与单击判定
    if (delta.distance > _moveCancelDistance) {
      _longPressTimer?.cancel();
    }

    // 倍速快进手势：上滑锁定 / 下滑解锁（此阶段禁用拖动切集）
    if (_longPressFired && _boostPhase != _BoostPhase.none) {
      _updateBoost(delta);
      return;
    }

    // 垂直拖动切集：向上拖 → 下一个，向下拖 → 上一个（每次按下一次）
    if (!_switched && delta.dy.abs() > _dragSwitchDistance) {
      _switched = true;
      delta.dy < 0 ? _next() : _previous();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _pointers.remove(event.pointer);
    _endPinchIfNeeded();
    _longPressTimer?.cancel();
    final down = _downPosition;
    _downPosition = null;
    if (down == null) return;

    // 长按加速：松开时按当前状态 锁定 / 取消 / 解锁
    if (_longPressFired && _boostPhase != _BoostPhase.none) {
      _finishBoost();
      return;
    }

    // 长按已触发 / 已切集 / 移动超阈值：不算单击
    if (_longPressFired || _switched) return;
    if ((event.position - down).distance > _moveCancelDistance) return;

    _togglePlayPause();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
    _endPinchIfNeeded();
    _longPressTimer?.cancel();
    _downPosition = null;
    _longPressFired = false;
    _switched = false;
    // 手势被系统打断：加速未锁定则取消；解锁中途回到锁定
    if (_boostPhase == _BoostPhase.holding || _boostPhase == _BoostPhase.armed) {
      _cancelBoost();
    } else if (_boostPhase == _BoostPhase.unholding ||
        _boostPhase == _BoostPhase.unarmed) {
      setState(() => _boostPhase = _BoostPhase.locked);
    }
  }

  /// 还原视频原始缩放比例（供页面"还原比例"按钮调用）
  void resetScale() {
    if (_scale == 1.0) return;
    setState(() => _scale = 1.0);
    widget.onScaleChanged?.call(1.0);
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
        return Stack(
          fit: StackFit.expand,
          children: [
            // 视频 + 手势监听层
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
              onPointerSignal: _onPointerSignal,
              child: _buildPlayer(fitMode),
            ),
            // 缩放后：正下方显示"还原比例"按钮（文字 + 高斯模糊背景）。
            // 放在手势监听层之外，避免点击按钮时误触播放/暂停。
            // bottom 180：位于底部信息/操作覆盖层上方，不遮挡内容
            if (_scale != 1.0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 180,
                child: Center(
                  child: _RestoreScaleButton(onTap: resetScale),
                ),
              ),
            // 长按倍速快进：底部提示（2.0 倍速快进中 + 锁定/解锁操作提示）。
            // IgnorePointer：点击穿透到视频，不影响单击暂停/播放
            if (_boostPhase != _BoostPhase.none)
              Positioned(
                left: 0,
                right: 0,
                bottom: 220,
                child: IgnorePointer(
                  child: Center(child: _BoostOverlay(phase: _boostPhase)),
                ),
              ),
          ],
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
          // 视频：contain 完整显示 / fill 放大裁剪充满屏幕，
          // 外层按双指缩放比例缩放（默认 1.0 原始比例；超出屏幕部分由
          // 外层 Stack 裁掉 → 放大是"放大裁切"，缩小是"缩小留黑边"）
          Transform.scale(
            scale: _scale,
            child: FittedBox(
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

/// 缩放后的"还原比例"按钮：文字 + 高斯模糊玻璃背景，居中于视频正下方。
class _RestoreScaleButton extends StatelessWidget {
  const _RestoreScaleButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // opaque：独立消费点击，避免事件穿透到底部视频手势层（误触播放/暂停）
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 0.5,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.restart_alt, color: Colors.white, size: 16),
                SizedBox(width: 6),
                Text(
                  '还原比例',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 长按倍速快进底部提示：主文案（2.0 倍速快进中）+ 锁定 / 解锁操作提示
class _BoostOverlay extends StatelessWidget {
  const _BoostOverlay({required this.phase});

  final _BoostPhase phase;

  @override
  Widget build(BuildContext context) {
    final hint = switch (phase) {
      _BoostPhase.holding => '上滑锁定倍速',
      _BoostPhase.armed => '松开锁定倍速',
      _BoostPhase.locked => '长按左右，下滑取消锁定',
      _BoostPhase.unholding => '下滑取消锁定倍速',
      _BoostPhase.unarmed => '松开取消锁定',
      _BoostPhase.none => '',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _pill(icon: Icons.fast_forward_rounded, text: '2.0 倍速快进中', primary: true),
        const SizedBox(height: 10),
        _pill(text: hint),
      ],
    );
  }

  /// 玻璃提示胶囊：主文案用品牌主色高亮，提示文案半透明白
  Widget _pill({IconData? icon, required String text, bool primary = false}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            color: primary
                ? AppColors.primary.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.2),
              width: 0.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.white, size: 16),
                const SizedBox(width: 6),
              ],
              Text(
                text,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
