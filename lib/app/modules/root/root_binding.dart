import 'package:get/get.dart';

import '../home/home_controller.dart';
import '../profile/profile_controller.dart';
import '../search/search_controller.dart';
import '../theater/theater_controller.dart';
import 'network_controller.dart';
import 'playback_settings_controller.dart';
import 'root_controller.dart';
import 'system_ui_controller.dart';

/// Root 模块绑定：注册 Root 及其常驻子页面（Home / Theater / Profile / Search）的控制器。
///
/// 子页面由 IndexedStack 承载，不经过路由跳转，binding 不会自动触发，
/// 因此在 RootBinding 中统一 lazyPut 注册（常驻内存），
/// 保证切换底部导航时页面状态不丢失。
class RootBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<RootController>(() => RootController());
    Get.lazyPut<PlaybackSettingsController>(() => PlaybackSettingsController());
    Get.lazyPut<NetworkController>(() => NetworkController());
    // 系统 UI（沉浸式）控制器：需立即实例化，注册 WidgetsBinding 观察者
    // 监听物理旋转，故用 put 而非 lazyPut。
    Get.put<SystemUiController>(SystemUiController());
    Get.lazyPut<HomeController>(() => HomeController());
    Get.lazyPut<TheaterController>(() => TheaterController());
    Get.lazyPut<ProfileController>(() => ProfileController());
    Get.lazyPut<SearchController>(() => SearchController());
  }
}
