import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../core/app_constants.dart';
import '../../core/system_ui.dart';

/// 系统 UI 控制器：监听屏幕尺寸 / 方向变化，自动切换沉浸式模式。
///
/// - 启动时按当前方向应用（移动端竖屏 edge-to-edge、横屏沉浸式）。
/// - 物理旋转设备时（[didChangeMetrics]）自动跟随切换。
/// - 桌面端不做任何处理（系统栏由原生窗口管理）。
class SystemUiController extends GetxController with WidgetsBindingObserver {
  @override
  void onInit() {
    super.onInit();
    if (AppConstants.isDesktop) return;
    WidgetsBinding.instance.addObserver(this);
    _applyCurrent();
  }

  @override
  void onClose() {
    if (!AppConstants.isDesktop) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.onClose();
  }

  @override
  void didChangeMetrics() {
    if (AppConstants.isDesktop) return;
    _applyCurrent();
  }

  void _applyCurrent() {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    SystemUi.applyForSize(size);
  }
}
