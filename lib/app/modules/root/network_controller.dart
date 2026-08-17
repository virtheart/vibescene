import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:get/get.dart';

/// 网络状态控制器：实时监听断网 / 恢复。
///
/// - [isOnline]：当前是否联网（RxBool，UI 可监听）。
/// - [reconnectTick]：每次「断网 → 恢复」时自增，供播放器等需要
///   "恢复后自动刷新/重载"的组件监听触发重试。
class NetworkController extends GetxController {
  /// 是否联网（默认 true，探测失败时保持 true 避免误判断网）
  final RxBool isOnline = true.obs;

  /// 断网恢复计数：恢复瞬间自增，作为"刷新"信号广播给订阅方。
  final RxInt reconnectTick = 0.obs;

  StreamSubscription<List<ConnectivityResult>>? _sub;

  @override
  void onInit() {
    super.onInit();
    _init();
  }

  Future<void> _init() async {
    // 初始探测：拿不到结果（无插件实现/测试环境）时静默保持默认 true
    try {
      final results = await Connectivity().checkConnectivity();
      isOnline.value = _hasNetwork(results);
    } catch (_) {
      // 忽略：保持默认值
    }
    // 实时监听网络变化
    try {
      _sub = Connectivity().onConnectivityChanged.listen((results) {
        final online = _hasNetwork(results);
        final wasOnline = isOnline.value;
        isOnline.value = online;
        // 恢复网络：广播刷新信号（断网期间未加载成功的内容此时重试）
        if (online && !wasOnline) {
          reconnectTick.value++;
        }
      });
    } catch (_) {
      // 忽略：无法订阅时保持默认值
    }
  }

  /// 是否任意一种连接可用（wifi / 蜂窝 / 以太网等）
  bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  void onClose() {
    _sub?.cancel();
    super.onClose();
  }
}
