import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// 测试用假播放器平台：模拟原生视频播放器，避免测试环境依赖真实插件。
///
/// - [createWithOptions] 返回自增 playerId，并为每个播放器建一个
///   [StreamController]（与 video_player 官方测试 fake 一致）：
///   预先加入 initialized 事件，使 `VideoPlayerController.initialize()` 正常完成；
///   不关闭流，`dispose()` 里 await 取消订阅时能立即返回。
/// - [getPosition] 恒返回 0，避免播放器内部周期性刷新产生持续动画帧；
/// - 记录 [created] / [disposed] / [speeds] / [playing]，供回归测试断言
///   播放器实例独立、倍速施加与暂停/恢复行为正确；
/// - 其余操作均为空实现。
class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  int _nextPlayerId = 1;

  final Map<int, StreamController<VideoEvent>> _streams = {};

  /// 已创建的播放器 id（按创建顺序；id 重复即存在全局共享实例的 bug）
  final List<int> created = [];

  /// 已释放的播放器 id
  final List<int> disposed = [];

  /// 每个播放器最近一次设置的倍速
  final Map<int, double> speeds = {};

  /// 每个播放器是否被要求播放
  final Map<int, bool> playing = {};

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async => _create();

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async =>
      _create();

  int _create() {
    final id = _nextPlayerId++;
    created.add(id);
    final stream = StreamController<VideoEvent>();
    _streams[id] = stream;
    // 预置 initialized 事件：订阅时立即完成 initialize()
    stream.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(1920, 1080),
        rotationCorrection: 0,
      ),
    );
    return id;
  }

  @override
  Future<void> dispose(int playerId) async {
    disposed.add(playerId);
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {
    playing[playerId] = true;
  }

  @override
  Future<void> pause(int playerId) async {
    playing[playerId] = false;
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {
    speeds[playerId] = speed;
  }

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
  Stream<VideoEvent> videoEventsFor(int playerId) => _streams[playerId]!.stream;

  @override
  Widget buildView(int playerId) => const ColoredBox(color: Colors.black);
}
