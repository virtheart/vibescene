import 'package:wakelock_plus/wakelock_plus.dart';

/// 屏幕常亮服务：引用计数 + 全局开关。
///
/// 仅在"至少有一个视频正在播放"时保持屏幕常亮；全部暂停/未播放时释放，
/// 允许系统正常息屏。多个播放器（PageView 相邻页）并发 play/pause 时，
/// 引用计数保证常亮状态正确（有任一在播即常亮，全部停止才关闭）。
class WakelockService {
  WakelockService._();

  /// 当前持有常亮的播放器数量
  static int _holders = 0;

  /// 某个播放器开始播放时调用（持有常亮）。
  static void acquire() {
    _holders++;
    // 幂等：插件内部已处理重复 enable；测试/无平台环境忽略异常
    WakelockPlus.enable().catchError((Object _) {});
  }

  /// 某个播放器暂停/停止时调用（释放一个持有）。
  static void release() {
    if (_holders > 0) _holders--;
    if (_holders == 0) {
      WakelockPlus.disable().catchError((Object _) {});
    }
  }
}
