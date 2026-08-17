import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:window_manager/window_manager.dart';

import '../core/app_constants.dart';
import '../core/system_ui.dart';
import '../core/theme/app_colors.dart';
import '../core/wakelock_service.dart';
import '../modules/root/network_controller.dart';
import '../modules/root/playback_settings_controller.dart';
import '../modules/root/root_controller.dart';
import '../routes/app_routes.dart';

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
/// - 纵向滑动翻页 / 鼠标滚轮由外层 PageView 原生处理。
///   注意：本组件不注册任何 Scale 手势——ScaleGestureRecognizer 在单指
///   拖动超过 pan slop 时也会抢赢竞技场，会吞掉外层 PageView 的翻页拖动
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

  /// 切换横屏 / 竖屏（供首页顶层"退出横屏"按钮复用，避免逻辑重复）：
  /// - 桌面端：窗口宽高互调（含比例锁与最小/最大尺寸约束同步互换，
  ///   尺寸与比例统一由 [AppConstants] 维护，与 main.dart 初始化一致）。
  /// - 移动端：切换系统屏幕方向（锁横屏 / 恢复竖屏）。
  static Future<void> toggleOrientation(BuildContext context) async {
    if (AppConstants.isDesktop) {
      final current = await windowManager.getSize();
      final isPortrait = current.height > current.width;
      if (isPortrait) {
        // 竖屏 → 横屏
        await windowManager.setAspectRatio(
          AppConstants.windowAspectRatioLandscape,
        );
        await windowManager.setMinimumSize(AppConstants.windowMinSizeLandscape);
        await windowManager.setMaximumSize(AppConstants.windowMaxSizeLandscape);
      } else {
        // 横屏 → 竖屏
        await windowManager.setAspectRatio(AppConstants.windowAspectRatio);
        await windowManager.setMinimumSize(AppConstants.windowMinSize);
        await windowManager.setMaximumSize(AppConstants.windowMaxSize);
      }
      await windowManager.setSize(Size(current.height, current.width));
    } else {
      final size = MediaQuery.sizeOf(context);
      final isPortrait = size.height > size.width;
      if (isPortrait) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        // 进入横屏：沉浸式（隐藏状态栏）
        SystemUi.applyLandscape();
      } else {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
        ]);
        // 恢复竖屏：edge-to-edge（透明系统栏）
        SystemUi.applyPortrait();
      }
    }
  }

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

  /// 本播放器是否持有屏幕常亮（避免重复 acquire/release）
  bool _wakelockHeld = false;

  /// 网络恢复信号订阅（断网期间加载失败 → 恢复后自动重试）
  StreamSubscription<int>? _netSub;

  // ── 长按倍速快进状态 ──
  /// 倍速快进手势状态
  _BoostPhase _boostPhase = _BoostPhase.none;

  /// 加速前的播放倍速（取消 / 解锁时恢复）
  double _speedBeforeBoost = 1.0;

  /// 锁定 / 解锁需上滑（下滑）的最小距离
  static const double _boostArmDistance = 120;

  /// 当前是否处于暂停态：暂停时中央持久显示"播放"图标提示可继续播放
  bool _showPaused = false;

  PlaybackSettingsController get _settings =>
      Get.find<PlaybackSettingsController>();

  @override
  void initState() {
    super.initState();
    _init();
    _listenNetwork();
  }

  /// 监听网络恢复：若当前视频因断网未加载成功（[ _failed ]），
  /// 网络恢复后自动重试加载；已成功加载则恢复时不做任何影响。
  void _listenNetwork() {
    if (!Get.isRegistered<NetworkController>()) return;
    _netSub = Get.find<NetworkController>().reconnectTick.listen((_) {
      if (_failed && mounted) {
        _failed = false;
        _init();
      }
    });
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
    _netSub?.cancel();
    _setPlaying(false);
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
        _setPlaying(true);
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
          _setPlaying(false);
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

  /// 视频状态监听：同步暂停态提示；播完通知信息流翻页（仅自动连播开启时，触发一次）
  void _onVideoUpdate() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    // 同步暂停态：暂停时持久显示"播放"图标
    _setPaused(!controller.value.isPlaying);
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
    _setPlaying(false);
    _setPaused(true);
  }

  void _resume() {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      final value = controller.value;
      // 播完的视频重新回到本页：从头重播（对齐翻页重播体验）
      if (value.duration.inMilliseconds > 0 &&
          value.position.inMilliseconds >= value.duration.inMilliseconds - 40) {
        _endFired = false;
        controller.seekTo(Duration.zero);
      }
      controller.play();
      _setPlaying(true);
      _setPaused(false);
    }
  }

  /// 同步屏幕常亮：播放中保持常亮，暂停/停止时释放（允许系统自动息屏）。
  void _setPlaying(bool playing) {
    if (playing && !_wakelockHeld) {
      _wakelockHeld = true;
      WakelockService.acquire();
    } else if (!playing && _wakelockHeld) {
      _wakelockHeld = false;
      WakelockService.release();
    }
  }

  /// 单击切换暂停/播放（暂停时中央持久显示"播放"图标）
  void _togglePlayPause() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
      _setPlaying(false);
      _setPaused(true);
    } else {
      controller.play();
      _setPlaying(true);
      _setPaused(false);
    }
  }

  /// 同步暂停态提示：暂停时持久显示"播放"图标，播放中隐藏
  void _setPaused(bool paused) {
    if (mounted && _showPaused != paused) {
      setState(() => _showPaused = paused);
    }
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

  // ── 长按 / 单击（GestureDetector，参与手势竞技场） ────────────

  /// 长按开始：左右 30% → 2.0 倍速快进；中间 40% → 播放设置抽屉。
  /// 长按胜出竞技场后，同一手指的拖动被拒绝 → 上滑锁定倍速不带动翻页
  void _onLongPressStart(LongPressStartDetails details) {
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
    if (_boostPhase == _BoostPhase.holding ||
        _boostPhase == _BoostPhase.armed) {
      _cancelBoost();
    } else if (_boostPhase == _BoostPhase.unholding ||
        _boostPhase == _BoostPhase.unarmed) {
      setState(() => _boostPhase = _BoostPhase.locked);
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
    return Obx(() {
      // 读取以建立依赖
      _settings.speed.value;
      _settings.autoAdvance.value;
      final fitMode = _settings.fitMode.value;
      // build 后应用副作用
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) applySettings();
      });

      // 横竖屏判断：以窗口宽高比为准（电脑端无系统屏幕方向概念）。
      // 窗口尺寸变化（如桌面端全屏宽高互调）会触发重建，此处实时反映。
      final size = MediaQuery.sizeOf(context);
      final isLandscape = size.width >= size.height;
      final controller = _controller;
      final isHorizontalVideo =
          controller != null &&
          controller.value.isInitialized &&
          controller.value.aspectRatio > 1.0;
      // 横视频 + 当前激活页：显示全屏 / 退出全屏按钮
      final showFullscreenButton = widget.active && isHorizontalVideo;

      return Stack(
        fit: StackFit.expand,
        children: [
          // 单击 / 长按检测层（参与竞技场：单指垂直拖 → 外层 PageView
          // 翻页获胜；不注册任何 Scale 手势，避免抢走翻页拖动）
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _togglePlayPause,
            onLongPressStart: _onLongPressStart,
            onLongPressMoveUpdate: _onLongPressMoveUpdate,
            onLongPressEnd: _onLongPressEnd,
            onLongPressCancel: _onLongPressCancel,
            child: _buildPlayer(fitMode),
          ),
          // 全屏控制：竖屏时"全屏播放"按钮贴在视频画面正下方，
          // 横屏时右上角显示"退出全屏"按钮。
          // 放在手势层之外，避免点击按钮误触播放/暂停
          ..._buildFullscreenControls(
            show: showFullscreenButton,
            isLandscape: isLandscape,
            size: size,
            controller: controller,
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
    });
  }

  /// 构建全屏控制（竖屏 / 横屏两态）：
  /// - 竖屏：横视频按 contain 居中显示（宽=屏宽、高=屏宽/宽高比），
  ///   "全屏播放"按钮贴在视频画面底部下方 12px，避免远离画面。
  /// - 横屏：右上角"退出全屏"按钮（左侧菜单按钮由 build 顶层独立渲染）。
  List<Widget> _buildFullscreenControls({
    required bool show,
    required bool isLandscape,
    required Size size,
    required VideoPlayerController? controller,
  }) {
    if (!show) return const [];
    if (isLandscape) {
      // 横屏"退出横屏"按钮已上移到首页顶层悬浮层（与 Tab 同处一行、对齐菜单），
      // 由 HomePage 统一渲染，故此处不再渲染。
      return const [];
    }
    final aspect = controller!.value.aspectRatio;
    final videoH = aspect > 0 ? size.width / aspect : 0.0;
    final videoBottom = (size.height + videoH) / 2;
    return [
      Positioned(
        left: 0,
        right: 0,
        top: videoBottom + 12,
        child: Center(
          child: _FullscreenButton(landscape: false, onTap: _toggleOrientation),
        ),
      ),
    ];
  }

  /// 切换横屏 / 竖屏：桌面端宽高互调，移动端切换系统方向
  Future<void> _toggleOrientation() async {
    await AppVideoPlayer.toggleOrientation(context);
  }

  Widget _buildPlayer(PlaybackFit fitMode) {
    final controller = _controller;

    if (_failed || controller == null) {
      // 加载中 / 失败占位
      return ColoredBox(
        color: const Color(0xFF0B0E1A),
        child: Center(
          child: _failed
              ? const Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white38,
                  size: 40,
                )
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
            fit: _effectiveFit(fitMode, controller),
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          // 暂停态提示：暂停时中央持久显示"播放"图标（提示可点击继续播放），
          // 播放中隐藏，避免图标一闪而过导致用户分不清当前是播放还是暂停。
          if (_showPaused)
            Center(child: IgnorePointer(child: const _PausedIndicator())),
        ],
      ),
    );
  }

  /// 实际生效的填充模式：
  /// - "原始比例"：始终完整显示（contain）
  /// - "充满屏幕"：窗口方向与视频方向一致时裁剪充满（cover）；
  ///   方向相反时（竖屏看横视频 / 横屏看竖视频）完整显示（contain）避免裁剪。
  /// 窗口方向用当前窗口宽高比判断（电脑端无系统屏幕方向概念）。
  BoxFit _effectiveFit(PlaybackFit fitMode, VideoPlayerController controller) {
    if (fitMode != PlaybackFit.fill) return BoxFit.contain;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width >= size.height;
    final isHorizontalVideo = controller.value.aspectRatio > 1.0;
    if (isLandscape != isHorizontalVideo) return BoxFit.contain;
    return BoxFit.cover;
  }
}

/// 顶部玻璃按钮（菜单 / 退出全屏）的液态玻璃参数（暗色视频背景，参照 demo 暗色配置）
const LiquidGlassSettings _kTopButtonGlass = LiquidGlassSettings(
  glassColor: Color(0xA6262626),
  thickness: 18.0,
  blur: 1.8,
  lightIntensity: 0.18,
  ambientStrength: 0.0,
  fresnelStrength: 0.0,
  chromaticAberration: 0.01,
  refractiveIndex: 1.2,
  saturation: 1.0,
  shadowElevation: 0.0,
);

/// 顶部左侧菜单按钮：三条等长杠（菜单）图标，点开玻璃菜单。
/// 通用菜单入口（非登录专用）：未登录时显示"登录"，登录后可在此
/// 扩展更多选项（个人中心、设置、消息等）。
///
/// 公开为 [MenuButton] 供首页顶层悬浮层复用（与顶部 Tab 同处一行，
/// 避免随 PageView 翻页而上下移动）。
class MenuButton extends StatelessWidget {
  const MenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassMenu(
      menuWidth: 200,
      menuBorderRadius: 32,
      quality: GlassQuality.premium,
      settings: _kTopButtonGlass,
      triggerBuilder: (context, toggleMenu) => GlassButton(
        onTap: toggleMenu,
        width: 44,
        height: 44,
        shape: const LiquidRoundedRectangle(borderRadius: 22),
        quality: GlassQuality.premium,
        useOwnLayer: true,
        persistPressOnDrag: true,
        ambientBaseLight: 0.0,
        settings: _kTopButtonGlass,
        icon: const Icon(Icons.menu, color: Colors.white, size: 24),
      ),
      items: [
        GlassMenuItem(
          title: '登录',
          icon: const Icon(Icons.login, size: 20),
          iconColor: Colors.white,
          titleStyle: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            decoration: TextDecoration.none,
          ),
          onTap: () => Get.toNamed(AppRoutes.login),
        ),
      ],
    );
  }
}

/// 横屏顶部右侧按钮：圆形液态玻璃，退出全屏。
///
/// 公开为 [ExitFullscreenButton] 供首页顶层悬浮层复用（与顶部 Tab 同处一行，
/// 对齐左侧菜单），作为首页固定控件在横屏时常驻显示。
class ExitFullscreenButton extends StatelessWidget {
  const ExitFullscreenButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassButton(
      onTap: onTap,
      width: 44,
      height: 44,
      shape: const LiquidOval(),
      quality: GlassQuality.premium,
      useOwnLayer: true,
      persistPressOnDrag: true,
      ambientBaseLight: 0.0,
      settings: _kTopButtonGlass,
      icon: const Icon(Icons.fullscreen_exit, color: Colors.white, size: 24),
    );
  }
}

/// 暂停态中央提示：半透明圆底 + 播放图标，持久显示（暂停时可见、播放中隐藏）
class _PausedIndicator extends StatelessWidget {
  const _PausedIndicator();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Icon(
        Icons.play_arrow_rounded,
        size: 48,
        color: Colors.white.withValues(alpha: 0.92),
      ),
    );
  }
}

/// 横视频全屏切换按钮：文字 + 高斯模糊玻璃背景，居中于视频正下方。
/// 竖屏时显示"全屏播放"（点击进入横屏），横屏时显示"退出全屏"。
class _FullscreenButton extends StatelessWidget {
  const _FullscreenButton({required this.landscape, required this.onTap});

  final bool landscape;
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  landscape ? Icons.fullscreen_exit : Icons.fullscreen,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  landscape ? '退出全屏' : '全屏播放',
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
        _pill(
          icon: Icons.fast_forward_rounded,
          text: '2.0 倍速快进中',
          primary: true,
        ),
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
