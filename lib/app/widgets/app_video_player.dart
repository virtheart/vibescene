import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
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

/// 可复用的单视频播放组件（配合纵向 PageView 信息流使用）：
/// - 播放单个 asset 视频（[assetPath]），播完通过 [onFinished] 通知
///   信息流翻页（自动连播开启时）
/// - 页面激活状态（[active]）：false 时暂停（非当前页 / 页面失焦），
///   恢复 true 时继续播放；播完的视频回看时从头重播
/// - 手势交互（视频区域内，与外层 PageView 翻页在手势竞技场中协同）：
///   - 单击：暂停 / 继续播放（Tap 与翻页 Drag 竞技场自动裁决）
///   - 长按 0.5 秒：左/右 30% → 2.0 倍速快进（上滑锁定 / 下滑解锁），
///     中间 40% → 弹出播放设置抽屉（[onLongPressSettings]）。
///     长按胜出后同一手指的拖动被竞技场拒绝 → 倍速锁定滑动不带动翻页
///   - 双指捏合：放大 / 缩小视频（ScaleGestureRecognizer 参与竞技场，
///     忽略 rotation → 禁止旋转；双指获胜后翻页拖动被拒，
///     且外层 VideoFeed 会冻结翻页 → 缩放期间页面不滚动）
/// - 纵向滑动翻页 / 鼠标滚轮由外层 PageView 原生处理
/// - 深空黑背景（沉浸式观影）
/// - 加载失败时显示占位（如资源缺失 / 无原生播放器环境）
class AppVideoPlayer extends StatefulWidget {
  const AppVideoPlayer({
    super.key,
    required this.assetPath,
    this.active = true,
    this.muted = true,
    this.onLongPressSettings,
    this.onFinished,
  });

  /// assets 中的视频路径
  final String assetPath;

  /// 是否激活（激活才播放，失焦暂停；非当前页保持首帧暂停）
  final bool active;

  /// 是否静音播放
  final bool muted;

  /// 长按 0.5 秒回调（弹出播放设置抽屉）
  final VoidCallback? onLongPressSettings;

  /// 播放完成回调（自动连播开启时触发一次；重新激活时重置）
  final VoidCallback? onFinished;

  @override
  State<AppVideoPlayer> createState() => _AppVideoPlayerState();
}

class _AppVideoPlayerState extends State<AppVideoPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;

  /// 已触发播放完成回调（避免重复翻页；重新激活时重置）
  bool _endFired = false;

  /// 初始化序号：每次 [_init] 递增，异步等待结束后校验，
  /// 防止旧初始化结果覆盖新一轮（快速切页时序错乱）
  int _initSeq = 0;

  // ── 双指缩放状态（ScaleGestureRecognizer，参与手势竞技场） ──
  /// 当前按下的指针 id（仅计数：双指期间长按防御）
  final Set<int> _pointers = {};

  /// 进入缩放时的初始比例（onScaleStart 记录，用相对 scale 换算）
  double _scaleAtPinchStart = 1.0;

  /// 当前缩放比例（1.0 = 原始比例）
  double _scale = 1.0;

  // ── 长按倍速快进状态 ──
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

  /// 双指缩放范围（缩小下限 / 放大上限）
  static const double minScale = 0.5;
  static const double maxScale = 4.0;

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
    // 视频源变化：重新初始化
    if (widget.assetPath != oldWidget.assetPath) {
      _failed = false;
      _endFired = false;
      _init();
      return;
    }
    // 激活状态变化：失焦暂停 / 回来继续（播完的从头重播）
    if (widget.active != oldWidget.active) {
      widget.active ? _resume() : _pause();
    }
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    // 切换视频时还原缩放比例（新视频从原始比例开始）
    if (_scale != 1.0) {
      _scale = 1.0;
    }
    // 序号守卫：标记本次初始化，等待结束后校验是否已被新一轮取代
    final seq = ++_initSeq;
    final old = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await old?.dispose();

    final controller = VideoPlayerController.asset(widget.assetPath);
    try {
      // 初始化超时兜底：资源缺失 / 无原生播放器（如测试环境）时降级为占位
      await controller.initialize().timeout(const Duration(seconds: 3));
      // 竞态守卫：等待期间已切页 / 组件已卸载 → 丢弃本次结果
      if (seq != _initSeq || !mounted) {
        await controller.dispose();
        return;
      }
      // 自动连播关闭时单个循环；开启时靠完成回调翻页
      await controller.setLooping(!_settings.autoAdvance.value);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.setPlaybackSpeed(_settings.speed.value);
      controller.addListener(_onVideoUpdate);
      if (widget.active) {
        await controller.play();
      }
      // 竞态守卫：播放等待期间已切页 → 丢弃本次结果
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
      } else {
        await controller.dispose();
      }
    } catch (_) {
      // 资源缺失或测试环境无原生播放器时降级为占位
      await controller.dispose();
      if (mounted && seq == _initSeq) setState(() => _failed = true);
    }
  }

  /// 视频状态监听：播完通知信息流翻页（仅自动连播开启时，触发一次）
  void _onVideoUpdate() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!_settings.autoAdvance.value || _endFired) return;

    final duration = controller.value.duration;
    final position = controller.value.position;
    if (duration.inMilliseconds > 0 &&
        position.inMilliseconds >= duration.inMilliseconds - 40) {
      _endFired = true;
      widget.onFinished?.call();
    }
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
      final value = controller.value;
      // 播完的视频重新回到本页：从头重播（对齐翻页重播体验）
      if (value.duration.inMilliseconds > 0 &&
          value.position.inMilliseconds >=
              value.duration.inMilliseconds - 40) {
        _endFired = false;
        controller.seekTo(Duration.zero);
      }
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

  // ── 双指缩放（ScaleGestureRecognizer，参与手势竞技场） ────────

  /// 双指手势在竞技场获胜开始：记录缩放基准，并处理与倍速快进的冲突。
  /// 双指获胜后 PageView 的翻页拖动被拒绝 → 缩放不会带动翻页
  void _onScaleStart(ScaleStartDetails details) {
    // 倍速加速手势与双指缩放冲突：未锁定则取消加速，解锁中途回到锁定
    switch (_boostPhase) {
      case _BoostPhase.holding:
      case _BoostPhase.armed:
        _cancelBoost();
        break;
      case _BoostPhase.unholding:
      case _BoostPhase.unarmed:
        _boostPhase = _BoostPhase.locked;
        break;
      default:
        break;
    }
    _scaleAtPinchStart = _scale;
  }

  /// 双指捏合更新：相对起始的比例更新缩放（忽略 rotation → 禁止旋转）
  void _onScaleUpdate(ScaleUpdateDetails details) {
    final next = (_scaleAtPinchStart * details.scale).clamp(minScale, maxScale);
    if (next != _scale) {
      setState(() => _scale = next);
    }
  }

  // ── 指针计数（原始监听，供双指期间长按防御） ──────────────────

  void _onPointerDown(PointerDownEvent event) {
    _pointers.add(event.pointer);
  }

  void _onPointerUp(PointerUpEvent event) {
    _pointers.remove(event.pointer);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
  }

  // ── 长按 / 单击（GestureDetector，参与手势竞技场） ────────────

  /// 长按开始：左右 30% → 2.0 倍速快进；中间 40% → 播放设置抽屉。
  /// 长按胜出竞技场后，同一手指的拖动被拒绝 → 上滑锁定倍速不带动翻页
  void _onLongPressStart(LongPressStartDetails details) {
    // 双指缩放中：第二指的长按不重复触发
    if (_pointers.length >= 2) return;
    final zone = _zoneOf(details.globalPosition);
    if (zone == _HoldZone.middle) {
      widget.onLongPressSettings?.call();
    } else {
      _startBoost();
    }
  }

  /// 长按拖动：上滑锁定 / 下滑解锁倍速
  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_boostPhase == _BoostPhase.none) return;
    _updateBoost(details.offsetFromOrigin);
  }

  /// 长按松开：按当前状态 锁定 / 取消 / 解锁
  void _onLongPressEnd(LongPressEndDetails details) {
    if (_boostPhase != _BoostPhase.none) {
      _finishBoost();
    }
  }

  /// 长按手势被系统打断：加速未锁定则取消；解锁中途回到锁定
  void _onLongPressCancel() {
    if (_boostPhase == _BoostPhase.holding || _boostPhase == _BoostPhase.armed) {
      _cancelBoost();
    } else if (_boostPhase == _BoostPhase.unholding ||
        _boostPhase == _BoostPhase.unarmed) {
      setState(() => _boostPhase = _BoostPhase.locked);
    }
  }

  /// 还原视频原始缩放比例（供"还原比例"按钮调用）
  void resetScale() {
    if (_scale == 1.0) return;
    setState(() => _scale = 1.0);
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
            // 指针计数层（原始监听：双指期间长按防御）→
            // 单击 / 长按 / 双指缩放检测层（参与竞技场：
            // 单指垂直拖 → 外层 PageView 翻页；双指 → 缩放获胜，翻页被拒）
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _togglePlayPause,
                onLongPressStart: _onLongPressStart,
                onLongPressMoveUpdate: _onLongPressMoveUpdate,
                onLongPressEnd: _onLongPressEnd,
                onLongPressCancel: _onLongPressCancel,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                child: _buildPlayer(fitMode),
              ),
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
              fit: _effectiveFit(fitMode, controller),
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

  /// 实际生效的填充模式：移动端横屏时，非 16:9 的视频不参与
  /// "充满屏幕"（退化完整显示），避免竖屏视频在横屏状态下被
  /// 放大裁剪导致画面看不全
  BoxFit _effectiveFit(
    PlaybackFit fitMode,
    VideoPlayerController controller,
  ) {
    if (fitMode != PlaybackFit.fill) return BoxFit.contain;
    final orientation = mounted ? MediaQuery.maybeOrientationOf(context) : null;
    final mobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (mobile && orientation == Orientation.landscape) {
      // 宽高比接近 16:9（±0.1 容差）才横屏充满，其余完整显示
      final ratio = controller.value.aspectRatio;
      if ((ratio - 16 / 9).abs() > 0.1) return BoxFit.contain;
    }
    return BoxFit.cover;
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
