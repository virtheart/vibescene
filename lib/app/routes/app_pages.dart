import 'package:get/get.dart';

import '../modules/auth/login_page.dart';
import '../modules/root/root_binding.dart';
import '../modules/root/root_page.dart';
import 'app_routes.dart';

/// 应用路由表
abstract class AppPages {
  static const String initial = AppRoutes.root;

  static final List<GetPage> routes = [
    GetPage(
      name: AppRoutes.root,
      page: () => const RootPage(),
      binding: RootBinding(),
    ),
    GetPage(name: AppRoutes.login, page: () => const LoginPage()),
    // TODO: 后续二级页面在这里追加，例如：
    // GetPage(
    //   name: AppRoutes.homeDetail,
    //   page: () => const HomeDetailPage(),
    //   binding: HomeDetailBinding(),
    // ),
  ];
}
