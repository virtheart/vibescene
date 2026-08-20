import 'package:get/get.dart';

import '../../core/app_constants.dart';
import '../auth/auth_controller.dart';
import '../../data/api_video_client.dart';
import '../../data/video_repository.dart';
import '../home/home_controller.dart';
import '../profile/profile_controller.dart';
import '../search/search_controller.dart';
import '../theater/theater_controller.dart';
import 'network_controller.dart';
import 'playback_settings_controller.dart';
import 'root_controller.dart';
import 'system_ui_controller.dart';

/// Root 模块绑定：注册全局基础设施与各常驻子页面控制器。
///
/// 作为 GetMaterialApp 的 [GetMaterialApp.initialBinding] 全局执行，
/// 使登录页 / 主界面 / 播放页都可访问网络层与登录态。
class RootBinding extends Bindings {
  @override
  void dependencies() {
    // 以下基础设施允许测试在启动前注入替身（如 MockVideoRepository）：
    // 已注册的类型不再重复注册，避免与测试注入冲突。

    // 网络与登录态（需最先注册：ApiVideoClient 是 AuthController 依赖）
    if (!Get.isRegistered<ApiVideoClient>()) {
      Get.put<ApiVideoClient>(
        ApiVideoClient(baseUrl: AppConstants.apiBaseUrl),
      );
    }
    if (!Get.isRegistered<AuthController>()) {
      Get.put<AuthController>(AuthController());
    }
    // 页面统一数据源：真实 API（测试可注入 MockVideoRepository）
    if (!Get.isRegistered<VideoRepository>()) {
      Get.put<VideoRepository>(
        ApiVideoRepository(Get.find<ApiVideoClient>()),
      );
    }

    if (!Get.isRegistered<RootController>()) {
      Get.lazyPut<RootController>(() => RootController());
    }
    if (!Get.isRegistered<PlaybackSettingsController>()) {
      Get.lazyPut<PlaybackSettingsController>(() => PlaybackSettingsController());
    }
    if (!Get.isRegistered<NetworkController>()) {
      Get.lazyPut<NetworkController>(() => NetworkController());
    }
    // 系统 UI（沉浸式）控制器：需立即实例化，监听物理旋转
    if (!Get.isRegistered<SystemUiController>()) {
      Get.put<SystemUiController>(SystemUiController());
    }
    if (!Get.isRegistered<HomeController>()) {
      Get.lazyPut<HomeController>(
        () => HomeController(repository: Get.find<VideoRepository>()),
      );
    }
    if (!Get.isRegistered<TheaterController>()) {
      Get.lazyPut<TheaterController>(
        () => TheaterController(repository: Get.find<VideoRepository>()),
      );
    }
    if (!Get.isRegistered<ProfileController>()) {
      Get.lazyPut<ProfileController>(
        () => ProfileController(repository: Get.find<VideoRepository>()),
      );
    }
    if (!Get.isRegistered<SearchController>()) {
      Get.lazyPut<SearchController>(() => SearchController());
    }
  }
}