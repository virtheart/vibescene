/// 应用路由名称常量
abstract class AppRoutes {
  static const String root = '/';

  /// 登录页（启动未登录 / 401 时进入）
  static const String login = '/login';

  /// 通用播放页（我的收藏 / 点赞的视频信息流）
  static const String playlist = '/playlist';

  /// 收藏夹详情页（两列宫格）
  static const String folderDetail = '/folderDetail';
}
