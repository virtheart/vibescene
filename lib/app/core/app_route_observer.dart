import 'package:flutter/widgets.dart';

/// 全局路由观察者：供根页面感知"是否被二级页面（如登录页）覆盖"，
/// 覆盖时暂停视频，返回时恢复。
final RouteObserver<PageRoute> appRouteObserver = RouteObserver<PageRoute>();
