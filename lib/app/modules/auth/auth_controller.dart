import 'dart:convert';

import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_constants.dart';
import '../../data/api_video_client.dart';

/// 全局 token 缓存：与 SharedPreferences 同步的内存快照。
/// ApiVideoClient 的请求拦截器直接读它，避免与 AuthController 强耦合。
abstract final class TokenCache {
  static String token = '';
}

/// 登录态控制器：负责登录 / 登出、token 与用户信息的持久化。
///
/// - 登录成功后把 token 写入 [TokenCache] 与 SharedPreferences，
///   之后所有请求自动携带 `Authorization: Bearer <token>`。
/// - 未登录（无有效 token）时 App 启动会先进入登录页。
class AuthController extends GetxController {
  final ApiVideoClient _client = Get.find<ApiVideoClient>();

  /// 是否已登录（有 token）
  final RxBool isLoggedIn = false.obs;

  /// 当前 token
  final RxString token = ''.obs;

  /// 当前登录用户信息（backing：{ "id":..., "username":... }）
  final RxMap<String, dynamic> user = <String, dynamic>{}.obs;

  late final SharedPreferences _prefs;

  @override
  void onInit() async {
    super.onInit();
    _prefs = await SharedPreferences.getInstance();
    _restore();
  }

  /// 从本地存储恢复登录态
  void _restore() {
    final saved = _prefs.getString(AppConstants.authTokenKey) ?? '';
    token.value = saved;
    TokenCache.token = saved;
    isLoggedIn.value = saved.isNotEmpty;
    final userStr = _prefs.getString(AppConstants.authUserKey);
    if (userStr != null && userStr.isNotEmpty) {
      try {
        user.value = Map<String, dynamic>.from(jsonDecode(userStr));
      } catch (_) {
        user.clear();
      }
    }
  }

  /// 登录：成功持久化并返回 true；失败抛出（由登录页展示提示）
  Future<bool> login(String username, String password) async {
    final result = await _client.login(username, password);
    token.value = result.token;
    TokenCache.token = result.token;
    user.value = result.user;
    isLoggedIn.value = true;
    await _prefs.setString(AppConstants.authTokenKey, result.token);
    await _prefs.setString(
      AppConstants.authUserKey,
      jsonEncode(result.user),
    );
    return true;
  }

  /// 登出：清空本地与内存中的登录态
  Future<void> logout() async {
    token.value = '';
    TokenCache.token = '';
    user.clear();
    isLoggedIn.value = false;
    await _prefs.remove(AppConstants.authTokenKey);
    await _prefs.remove(AppConstants.authUserKey);
  }
}