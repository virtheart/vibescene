import 'package:flutter/material.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// 测试用假播放器平台：模拟原生视频播放器，避免测试环境依赖真实插件。
///
/// - [createWithOptions] 返回自增 playerId；
/// - [videoEventsFor] 订阅时立即发送 initialized 事件（10s / 1080p），
///   使 `VideoPlayerController.initialize()` 正常完成；
/// - [getPosition] 恒返回 0，避免播放器内部周期性刷新产生持续动画帧；
/// - 其余操作均为空实现。
class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  int _nextPlayerId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async => _nextPlayerId++;

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async =>
      _nextPlayerId++;

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {}

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    // 每次订阅立即发送 initialized 事件，使 initialize() 完成
    return Stream<VideoEvent>.multi((controller) {
      controller.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(1920, 1080),
          rotationCorrection: 0,
        ),
      );
    });
  }

  @override
  Widget buildView(int playerId) => const ColoredBox(color: Colors.black);
}
