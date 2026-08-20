import 'package:get/get.dart';

import '../modules/auth/auth_controller.dart';
import '../modules/auth/login_page.dart';
import '../modules/profile/folder_detail_page.dart';
import '../modules/root/root_page.dart';
import '../widgets/video_feed_page.dart';
import 'app_routes.dart';

/// 应用路由表
abstract class AppPages {
  /// 初始页：未登录（无 token）先进登录页，已登录进主界面
  static String get initial =>
      TokenCache.token.isEmpty ? AppRoutes.login : AppRoutes.root;

  static final List<GetPage> routes = [
    GetPage(
      name: AppRoutes.root,
      page: () => const RootPage(),
    ),
    GetPage(name: AppRoutes.login, page: () => const LoginPage()),
    GetPage(name: AppRoutes.playlist, page: () => const VideoFeedPage()),
    GetPage(
      name: AppRoutes.folderDetail,
      page: () => const FavoriteFolderPage(),
    ),
  ];
}
