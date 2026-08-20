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
import '../modules/root/playback_settings_controller.dart';
import '../routes/app_routes.dart';

/// 长按水平分区：左 30% / 中 40% / 右 30%（中 = 设置，左右 = 倍速快进）
enum _HoldZone { left, middle, right }

/// 单击/双击水平分区：左 30% / 中 40% / 右 30%（中 = 暂停/播放，左右 = 双击快进/快退）
enum _TapZone { left, middle, right }

/// 双击快进/快退方向
enum _SeekDirection { backward, forward }

/// 长按手势状态机
enum _HoldPhase {
  none, // 空闲
  boosting, // 加速中（2x）
  seeking, // 手动 seek 中（水平移动后）
}

/// 可复用的单视频播放组件（配合纵向 PageView 信息流使用）：
/// - 播放单个 asset 视频（[assetPath]），播完通过 [onFinished] 通知
///   信息流翻页（自动连播开启时）
/// - 页面激活状态（[active]）：false 时暂停（非当前页 / 页面失焦），
///   恢复 true 时继续播放；播完的视频回看时从头重播
/// - 手势交互（视频区域内，与外层 PageView 翻页在手势竞技场中协同）：
///   - 单击（仅中间 40%）：暂停 / 继续播放
///   - 双击左边 30%：倒退 10 秒
///   - 双击右边 30%：快进 10 秒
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
    this.speed = 1.0,
    this.autoAdvance = true,
    this.fitMode = PlaybackFit.fill,
    this.retryTick = 0,
    this.disposeWhenInactive = false,
    this.onLongPressSettings,
    this.onFinished,
    this.onBoostChanged,
    this.onTap,
    this.playerFactory,
  });

  /// assets 中的视频路径
  final String assetPath;

  /// 是否激活（激活才播放，失焦暂停；非当前页保持首帧暂停）
  final bool active;

  /// 失焦时是否释放原生播放器（只保留组件状态，恢复激活后重新初始化）。
  /// 用于非当前业务页切走时释放解码器资源，避免 IndexedStack 长期驻留多个播放器；
  /// 信息流内部翻页（相邻页预加载）不开启本开关，保持滑动即播。
  final bool disposeWhenInactive;

  /// 是否静音播放
  final bool muted;

  /// 用户设置的播放倍速（由外层读取全局设置后传入，组件不自取）。
  /// 临时 2.0 倍速快进独立于本值，不会覆盖/泄漏。
  final double speed;

  /// 是否自动连续播放（关闭时当前视频循环播放）
  final bool autoAdvance;

  /// 画面显示模式（充满屏幕 / 原始比例）
  final PlaybackFit fitMode;

  /// 网络恢复信号计数：自增时若本视频因断网失败则自动重试加载。
  final int retryTick;

  /// 长按 0.5 秒回调（弹出播放设置抽屉）
  final VoidCallback? onLongPressSettings;

  /// 播放完成回调（自动连播开启时触发一次；重新激活时重置）
  final VoidCallback? onFinished;

  /// 倍速快进状态回调（进入/退出快进时通知，用于根层隐藏/恢复 UI）。
  /// 播放器不直接依赖 RootController，由外部统一管理 UI 显隐。
  final ValueChanged<bool>? onBoostChanged;

  /// 单击视频回调（除暂停/播放外，额外通知根层隐藏 UI）。
  final VoidCallback? onTap;

  /// 播放器工厂（测试/自定义注入用）：默认 [VideoPlayerController.asset]。
  final VideoPlayerController Function(String assetPath)? playerFactory;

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

  // ── 长按手势状态 ──
  /// 长按手势状态
  _HoldPhase _holdPhase = _HoldPhase.none;

  /// seek 模式下的目标位置
  Duration? _seekTarget;

  /// seek 模式下的初始位置（用于计算 seek 位移）
  Duration? _seekStartPosition;

  /// 水平拖动阈值：超过此距离进入 seek 模式
  static const double _seekArmDistance = 30;

  /// 当前是否处于暂停态：暂停时中央持久显示"播放"图标提示可继续播放
  bool _showPaused = false;

  // ── 双击快进/快退状态 ──
  /// 双击快进/快退的方向和视觉反馈状态
  _SeekDirection? _seekDirection;

  @override
  void initState() {
    super.initState();
    // 初始即处于"释放"状态（非当前业务页）时不创建原生控制器，
    // 恢复激活时再初始化，避免 IndexedStack 长期驻留解码器。
    if (_shouldHold) {
      _init();
    }
  }

  @override
  void didUpdateWidget(covariant AppVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 视频源变化：重新初始化（并释放上一视频残留的长按状态）
    if (widget.assetPath != oldWidget.assetPath) {
      _releaseHold();
      _failed = false;
      _endFired = false;
      _init();
      return;
    }
    // 播放设置变化：把倍速 / 循环同步到原生播放器
    if (widget.speed != oldWidget.speed ||
        widget.autoAdvance != oldWidget.autoAdvance) {
      applySettings();
    }
    // 网络恢复信号：断网期间加载失败 → 恢复后自动重试
    if (widget.retryTick != oldWidget.retryTick && _failed) {
      _failed = false;
      _init();
    }
    // 是否应持有原生控制器：激活中必须持有；失焦时若开启释放开关则释放，
    // 否则（信息流内相邻页预加载）保持暂停以支持滑到即播。
    final shouldHold = widget.active || !widget.disposeWhenInactive;
    final wasHolding = oldWidget.active || !oldWidget.disposeWhenInactive;
    if (shouldHold != wasHolding) {
      if (!shouldHold) {
        // 转为释放：释放长按状态与原生控制器，保留组件状态
        _teardown();
      } else if (_controller == null && !_failed) {
        // 重新持有：此前已释放则重新初始化（播放或暂停视 active 而定）
        _init();
      } else {
        _resume();
      }
    } else if (widget.active != oldWidget.active && shouldHold) {
      // 持有期间仅激活状态变化：失焦暂停 / 回来继续（播完的从头重播）
      if (!widget.active) {
        _releaseHold();
        _pause();
      } else {
        _resume();
      }
    }
  }

  @override
  void dispose() {
    // 释放残留的长按状态（恢复用户倍速、通知 UI 恢复），避免状态泄漏
    _releaseHold();
    _setPlaying(false);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    // 序号守卫：标记本次初始化，等待结束后校验是否已被新一轮取代
    final seq = ++_initSeq;
    final old = _controller;
    _controller = null;
    _endFired = false;
    if (mounted) setState(() {});
    await old?.dispose();

    final factory = widget.playerFactory;
    // 播放源支持本地资源（assets/）或远程 URL（http）。测试注入的 factory 优先。
    final controller = factory != null
        ? factory(widget.assetPath)
        : (widget.assetPath.startsWith('http')
              ? VideoPlayerController.networkUrl(Uri.parse(widget.assetPath))
              : VideoPlayerController.asset(widget.assetPath));
    try {
      // 初始化超时兜底：资源缺失 / 无原生播放器（如测试环境）时降级为占位
      // 大文件/网络延迟可能需要更长时间，给 30 秒超时
      await controller.initialize().timeout(const Duration(seconds: 30));
      // 竞态守卫：等待期间已切页 / 组件已卸载 → 丢弃本次结果
      if (seq != _initSeq || !mounted) {
        await controller.dispose();
        return;
      }
      // 自动连播关闭时单个循环；开启时靠完成回调翻页
      await controller.setLooping(!widget.autoAdvance);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.setPlaybackSpeed(_effectiveSpeed);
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
    } catch (e) {
      // 资源缺失或测试环境无原生播放器时降级为占位
      debugPrint('[AppVideoPlayer] Failed to init: $e');
      debugPrint('[AppVideoPlayer] URL: ${widget.assetPath}');
      await controller.dispose();
      if (mounted && seq == _initSeq) setState(() => _failed = true);
    }
  }

  /// 视频状态监听：同步暂停态提示；播完通知信息流翻页（仅自动连播开启时，触发一次）
  void _onVideoUpdate() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    // 运行期间解码/播放错误：降级为失败占位（仅触发一次）
    if (controller.value.hasError) {
      debugPrint('[AppVideoPlayer] Playback error: ${controller.value.errorDescription}');
      debugPrint('[AppVideoPlayer] URL: ${widget.assetPath}');
      _setPlaying(false);
      if (mounted && !_failed) {
        setState(() => _failed = true);
      }
      return;
    }
    // 同步暂停态：暂停时持久显示"播放"图标
    _setPaused(!controller.value.isPlaying);
    if (!widget.autoAdvance || _endFired) return;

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

  /// 是否应持有原生控制器：激活中必须持有；失焦且开启释放开关则不持有。
  bool get _shouldHold => widget.active || !widget.disposeWhenInactive;

  /// 释放原生播放器但保留本组件状态（页面/索引仍驻留）：
  /// 非当前业务页切走时释放解码器与屏幕常亮，恢复激活后重新初始化。
  void _teardown() {
    _releaseHold();
    _setPlaying(false);
    _controller?.dispose();
    _controller = null;
    if (mounted) setState(() {});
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

  // ── 长按手势处理 ─────────────────────────────────────────────

  /// 当前是否处于加速/seek 状态
  bool get _isHolding => _holdPhase != _HoldPhase.none;

  /// 实际应施加到播放器的倍速：加速/seek 中固定 2.0，否则用用户设置倍速。
  double get _effectiveSpeed => _isHolding ? 2.0 : widget.speed;

  /// 将倍速直接施加到当前播放器
  void _applySpeed(double speed) {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      controller.setPlaybackSpeed(speed);
    }
  }

  /// 释放长按状态：恢复用户倍速、清理 seek 状态
  void _releaseHold() {
    if (_holdPhase == _HoldPhase.none) return;
    _applySpeed(widget.speed);
    _holdPhase = _HoldPhase.none;
    _seekTarget = null;
    _seekStartPosition = null;
    // 通知根层恢复 UI
    final onChanged = widget.onBoostChanged;
    if (onChanged != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onChanged(false));
    }
    if (mounted) setState(() {});
  }

  /// 单击：仅中间区域切换暂停/播放 + 通知根层隐藏 UI
  /// 左右区域的单击不执行任何操作（由双击处理快进/快退）
  void _handleTap(TapDownDetails details) {
    final zone = _zoneOfTap(details.globalPosition);
    if (zone == _TapZone.middle) {
      _togglePlayPause();
      widget.onTap?.call();
    }
  }

  /// 双击：左边倒退10秒，右边快进10秒
  void _handleDoubleTap(TapDownDetails details) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final zone = _zoneOfTap(details.globalPosition);
    final position = controller.value.position;
    final duration = controller.value.duration;

    if (zone == _TapZone.left) {
      // 左边双击：倒退10秒
      final newPosition = position - const Duration(seconds: 10);
      controller.seekTo(newPosition < Duration.zero ? Duration.zero : newPosition);
      _showSeekFeedback(_SeekDirection.backward);
      HapticFeedback.lightImpact();
    } else if (zone == _TapZone.right) {
      // 右边双击：快进10秒
      final newPosition = position + const Duration(seconds: 10);
      controller.seekTo(newPosition > duration ? duration : newPosition);
      _showSeekFeedback(_SeekDirection.forward);
      HapticFeedback.lightImpact();
    }
  }

  /// 显示快进/快退视觉反馈
  void _showSeekFeedback(_SeekDirection direction) {
    setState(() => _seekDirection = direction);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _seekDirection = null);
    });
  }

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

  /// 单击/双击按下点所在水平分区（左 30% / 中 40% / 右 30%）
  _TapZone _zoneOfTap(Offset globalPos) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) {
      return _TapZone.middle;
    }
    final local = box.globalToLocal(globalPos);
    final ratio = local.dx / box.size.width;
    if (ratio < 0.3) return _TapZone.left;
    if (ratio > 0.7) return _TapZone.right;
    return _TapZone.middle;
  }

  // ── 长按 / 单击（GestureDetector，参与手势竞技场） ────────────

  /// 长按开始：左右 → 进入加速模式
  void _handleLongPressStart(LongPressStartDetails details) {
    final zone = _zoneOf(details.globalPosition);
    if (zone == _HoldZone.middle) {
      widget.onLongPressSettings?.call();
      return;
    }
    // 左右区域：进入加速模式
    _applySpeed(2.0);
    _holdPhase = _HoldPhase.boosting;
    _seekTarget = null;
    _seekStartPosition = null;
    widget.onBoostChanged?.call(true);
    HapticFeedback.lightImpact();
    if (mounted) setState(() {});
  }

  /// 长按拖动：水平移动超过阈值进入 seek 模式
  void _handleLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_holdPhase == _HoldPhase.none) return;

    final dx = details.offsetFromOrigin.dx.abs();

    // 加速模式下，水平移动超过阈值 → 进入 seek 模式
    if (_holdPhase == _HoldPhase.boosting && dx >= _seekArmDistance) {
      _holdPhase = _HoldPhase.seeking;
      // 记录初始位置
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        _seekStartPosition = controller.value.position;
        _seekTarget = controller.value.position;
        // 进入seek模式时暂停播放
        controller.pause();
      }
      HapticFeedback.mediumImpact();
      if (mounted) setState(() {});
    }

    // seek 模式下，继续水平移动更新目标位置
    if (_holdPhase == _HoldPhase.seeking && _seekStartPosition != null) {
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        final duration = controller.value.duration;
        // 根据视频时长动态调整灵敏度：视频越长，每像素对应的时间越长
        final msPerPixel = (duration.inSeconds * 50 / 60).clamp(50.0, 2000.0);
        final offsetMs = (details.offsetFromOrigin.dx * msPerPixel).round();
        var newPosition = _seekStartPosition! + Duration(milliseconds: offsetMs);
        // 限制在有效范围内
        if (newPosition < Duration.zero) newPosition = Duration.zero;
        if (newPosition > duration) newPosition = duration;
        _seekTarget = newPosition;
        // 立即跳转到目标位置（seekTo会刷新画面）
        controller.seekTo(newPosition);
      }
    }
  }

  /// 长按松开
  void _handleLongPressEnd(LongPressEndDetails details) {
    if (_holdPhase == _HoldPhase.none) return;

    if (_holdPhase == _HoldPhase.seeking) {
      // seek 模式：从目标位置继续播放
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        controller.play();
      }
    }

    // 恢复用户倍速
    _applySpeed(widget.speed);
    _holdPhase = _HoldPhase.none;
    _seekTarget = null;
    _seekStartPosition = null;
    widget.onBoostChanged?.call(false);
    HapticFeedback.lightImpact();
    if (mounted) setState(() {});
  }

  /// 长按手势被系统打断
  void _handleLongPressCancel() {
    _releaseHold();
  }

  /// 倍速 / 连播设置变化时刷新播放器（由 didUpdateWidget 触发）
  void applySettings() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    controller.setPlaybackSpeed(_effectiveSpeed);
    controller.setLooping(!widget.autoAdvance);
  }

  @override
  Widget build(BuildContext context) {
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

    // 视频超过1分钟显示进度条
    final showProgress = controller != null &&
        controller.value.isInitialized &&
        controller.value.duration.inSeconds > 60;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 单击 / 双击 / 长按检测层（参与竞技场：单指垂直拖 → 外层 PageView
        // 翻页获胜；不注册任何 Scale 手势，避免抢走翻页拖动）
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _handleTap,
          onDoubleTapDown: _handleDoubleTap,
          onLongPressStart: _handleLongPressStart,
          onLongPressMoveUpdate: _handleLongPressMoveUpdate,
          onLongPressEnd: _handleLongPressEnd,
          onLongPressCancel: _handleLongPressCancel,
          child: _buildPlayer(widget.fitMode),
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
        // 进度条：视频超过1分钟显示
        if (showProgress)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildProgressBar(controller!, isHorizontalVideo),
          ),
        // 长按状态：加速/seek 提示
        // IgnorePointer：点击穿透到视频，不影响单击暂停/播放
        if (_holdPhase != _HoldPhase.none)
          Positioned(
            left: 0,
            right: 0,
            bottom: 220,
            child: IgnorePointer(
              child: Center(child: _HoldOverlay(phase: _holdPhase, seekTarget: _seekTarget)),
            ),
          ),
        // 双击快进/快退：左右两侧的视觉反馈
        if (_seekDirection != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 220,
            child: IgnorePointer(
              child: Center(
                child: _SeekOverlay(direction: _seekDirection!),
              ),
            ),
          ),
      ],
    );
  }

  /// 构建进度条
  /// 16:9 视频：显示在视频下方（absolute position）
  /// 其他视频：显示在底部
  Widget _buildProgressBar(VideoPlayerController controller, bool isHorizontalVideo) {
    final duration = controller.value.duration;
    final position = controller.value.position;
    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    // 格式化时间
    String formatDuration(Duration d) {
      final minutes = d.inMinutes;
      final seconds = d.inSeconds.remainder(60);
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.6),
            Colors.transparent,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 进度条
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
              thumbColor: Colors.white,
              overlayColor: Colors.white.withValues(alpha: 0.2),
            ),
            child: Slider(
              value: progress.clamp(0.0, 1.0),
              onChanged: (value) {
                final newPosition = Duration(
                  milliseconds: (value * duration.inMilliseconds).round(),
                );
                controller.seekTo(newPosition);
              },
            ),
          ),
          // 时间显示
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDuration(position),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                Text(
                  formatDuration(duration),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
      // 失败 → 错误图标；激活中加载 → 转圈；失焦（已释放）→ 静态深色占位，
      // 避免失焦播放器长期显示动画导致帧循环。
      final Widget child;
      if (_failed) {
        child = const Icon(
          Icons.videocam_off_outlined,
          color: Colors.white38,
          size: 40,
        );
      } else if (widget.active) {
        child = const CircularProgressIndicator(color: Colors.white38);
      } else {
        child = const SizedBox.shrink();
      }
      return ColoredBox(
        color: const Color(0xFF0B0E1A),
        child: Center(child: child),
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

/// 长按状态底部提示：加速中 / seek 中
class _HoldOverlay extends StatelessWidget {
  const _HoldOverlay({required this.phase, this.seekTarget});

  final _HoldPhase phase;
  final Duration? seekTarget;

  @override
  Widget build(BuildContext context) {
    String formatDuration(Duration d) {
      final minutes = d.inMinutes;
      final seconds = d.inSeconds.remainder(60);
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }

    final hint = switch (phase) {
      _HoldPhase.boosting => '2.0 倍速快进中',
      _HoldPhase.seeking => '松开继续播放',
      _HoldPhase.none => '',
    };

    final text = phase == _HoldPhase.seeking && seekTarget != null
        ? '定位 ${formatDuration(seekTarget!)}'
        : hint;

    return _pill(
      icon: phase == _HoldPhase.boosting
          ? Icons.fast_forward_rounded
          : Icons.drag_handle,
      text: text,
      primary: phase == _HoldPhase.boosting,
    );
  }

  /// 玻璃提示胶囊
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

/// 双击快进/快退底部提示：显示快进/快退10秒的视觉反馈
class _SeekOverlay extends StatelessWidget {
  const _SeekOverlay({required this.direction});

  final _SeekDirection direction;

  @override
  Widget build(BuildContext context) {
    final isForward = direction == _SeekDirection.forward;
    return ClipRRect(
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
                isForward ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                isForward ? '快进 10 秒' : '快退 10 秒',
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
