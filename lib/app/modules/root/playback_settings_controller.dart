import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// 播放倍速（0.5 / 0.75 / 1.0 / 1.5 / 2.0 / 3.0）；
  /// 不持久化，每次启动恢复默认 1.0。
  final RxDouble speed = 1.0.obs;

  /// 画面显示模式（充满屏幕 / 原始比例）：默认充满屏幕；
  /// 选择持久化保存，下次启动保持用户上次的设置。
  final Rx<PlaybackFit> fitMode = PlaybackFit.fill.obs;

  /// 清屏播放：开启后隐藏左下角视频信息与右侧操作栏；
  /// 不持久化，每次启动默认关闭（即信息默认显示，仅用户手动开启后隐藏本次会话）。
  final RxBool cleanScreen = false.obs;

  /// 始终显示底部导航栏：默认开启，用户可手动关闭；
  /// 选择持久化保存，下次启动保持用户上次的设置。
  /// 开启后底部导航栏常驻显示，视频覆盖层（左下信息栏 / 右侧操作栏）
  /// 上移导航栏高度避让，导航栏贴底小间距停靠；关闭则恢复 hover 显隐。
  final RxBool alwaysShowNavBar = true.obs;

  /// 持久化存储键：是否始终显示底部导航栏
  static const String _kAlwaysShowNavBarKey = 'alwaysShowNavBar';

  /// 持久化存储键：画面显示模式
  static const String _kFitModeKey = 'fitMode';

  /// 用户是否已手动改过"始终显示导航栏"（防止异步加载覆盖用户刚做的切换）
  bool _userTouchedNavBar = false;

  /// 用户是否已手动改过"画面显示"（防止异步加载覆盖用户刚做的切换）
  bool _userTouchedFitMode = false;

  /// 可选倍速档位
  static const List<double> speedOptions = [0.5, 0.75, 1.0, 1.5, 2.0, 3.0];

  /// 倍速显示标签：整数不带小数点（1x / 2x / 3x），小数原样（0.5x / 0.75x）
  static String speedLabel(double speed) {
    final isInt = speed == speed.roundToDouble();
    return isInt ? '${speed.toInt()}x' : '${speed}x';
  }

  void setAutoAdvance(bool value) => autoAdvance.value = value;

  void setSpeed(double value) => speed.value = value;

  void setFitMode(PlaybackFit value) {
    _userTouchedFitMode = true;
    fitMode.value = value;
    // 异步持久化，下次启动恢复该设置
    _saveFitMode(value);
  }

  void setCleanScreen(bool value) => cleanScreen.value = value;

  @override
  void onInit() {
    super.onInit();
    // 启动时读取上次保存的"始终显示底部导航栏"与"画面显示"设置
    _loadPersistedSettings();
  }

  Future<void> _loadPersistedSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // 仅用户未手动切换过才应用持久化值；
      // 无持久化记录（首次启动）保持默认
      if (!_userTouchedNavBar) {
        alwaysShowNavBar.value = prefs.getBool(_kAlwaysShowNavBarKey) ?? true;
      }
      if (!_userTouchedFitMode) {
        final saved = prefs.getString(_kFitModeKey);
        if (saved != null) {
          for (final f in PlaybackFit.values) {
            if (f.name == saved) {
              fitMode.value = f;
              break;
            }
          }
        }
      }
    } catch (_) {
      // 平台存储不可用（如测试环境）时保持默认值
    }
  }

  void setAlwaysShowNavBar(bool value) {
    _userTouchedNavBar = true;
    alwaysShowNavBar.value = value;
    // 异步持久化，下次启动恢复该设置
    _saveAlwaysShowNavBar(value);
  }

  Future<void> _saveAlwaysShowNavBar(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAlwaysShowNavBarKey, value);
    } catch (_) {
      // 平台存储不可用（如测试环境）时静默忽略
    }
  }

  Future<void> _saveFitMode(PlaybackFit value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kFitModeKey, value.name);
    } catch (_) {
      // 平台存储不可用（如测试环境）时静默忽略
    }
  }
}
