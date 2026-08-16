import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// 可复用的本地视频播放组件：
/// - 播放 assets 中的视频，初始化后自动循环播放
/// - 深空黑背景（沉浸式观影）
/// - 加载失败时显示占位（如资源缺失 / 无原生播放器环境）
class AppVideoPlayer extends StatefulWidget {
  const AppVideoPlayer({
    super.key,
    required this.assetPath,
    this.muted = true,
    this.fit = BoxFit.contain,
  });

  /// assets 中的视频路径，如 `assets/videos/demo.mp4`
  final String assetPath;

  /// 是否静音播放（短视频信息流默认静音循环）
  final bool muted;

  /// 视频画面适配方式
  final BoxFit fit;

  @override
  State<AppVideoPlayer> createState() => _AppVideoPlayerState();
}

class _AppVideoPlayerState extends State<AppVideoPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.asset(widget.assetPath);
    try {
      // 初始化超时兜底：资源缺失 / 无原生播放器（如测试环境）时降级为占位
      await controller.initialize().timeout(const Duration(seconds: 3));
      await controller.setLooping(true);
      await controller.setVolume(widget.muted ? 0 : 1);
      await controller.play();
      if (mounted) {
        setState(() => _controller = controller);
      }
    } catch (_) {
      // 资源缺失或测试环境无原生播放器时降级为占位
      await controller.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
      child: Center(
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
