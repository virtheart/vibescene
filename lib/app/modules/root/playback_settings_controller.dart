import 'package:get/get.dart';

/// 画面显示模式
enum PlaybackFit {
  /// 充满屏幕（cover，裁剪填满）
  fill('充满屏幕'),

  /// 原始比例（contain，完整显示）
  contain('原始比例');

  const PlaybackFit(this.label);
  final String label;
}

/// 全局播放设置：长按抽屉中编辑，Home / Theater 播放器共享。
class PlaybackSettingsController extends GetxController {
  /// 是否自动连续播放（视频播完自动切下一个，列表末尾回到开头）；
  /// 关闭时当前视频循环播放。
  final RxBool autoAdvance = true.obs;

  /// 播放倍速（0.5 / 0.75 / 1.0 / 1.5 / 2.0 / 3.0）
  final RxDouble speed = 1.0.obs;

  /// 画面显示模式（充满屏幕 / 原始比例）
  final Rx<PlaybackFit> fitMode = PlaybackFit.contain.obs;

  /// 清屏播放：开启后隐藏左下角视频信息与右侧操作栏；
  /// 每次启动默认关闭（即信息默认显示，仅用户手动开启后隐藏本次会话）。
  final RxBool cleanScreen = false.obs;

  /// 可选倍速档位
  static const List<double> speedOptions = [0.5, 0.75, 1.0, 1.5, 2.0, 3.0];

  /// 倍速显示标签：整数不带小数点（1x / 2x / 3x），小数原样（0.5x / 0.75x）
  static String speedLabel(double speed) {
    final isInt = speed == speed.roundToDouble();
    return isInt ? '${speed.toInt()}x' : '${speed}x';
  }

  void setAutoAdvance(bool value) => autoAdvance.value = value;

  void setSpeed(double value) => speed.value = value;

  void setFitMode(PlaybackFit value) => fitMode.value = value;

  void setCleanScreen(bool value) => cleanScreen.value = value;
}
