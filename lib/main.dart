import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app/core/app_constants.dart';
import 'app/core/app_route_observer.dart';
import 'app/core/system_ui.dart';
import 'app/core/theme/app_colors.dart';
import 'app/modules/auth/auth_controller.dart';
import 'app/modules/root/root_binding.dart';
import 'app/routes/app_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 窗口配置仅桌面端生效；移动端跳过（window_manager 无移动端实现）
  if (AppConstants.isDesktop) {
    await _initDesktopWindow();
  } else {
    // 移动端：初始化系统 UI 为竖屏 edge-to-edge（透明状态栏/导航栏，
    // 避免安卓底部"小白条"区域背景泛白），首帧前应用避免闪烁。
    SystemUi.applyPortrait();
  }

  // 初始化液态玻璃渲染器（预热 Shader，避免首屏闪烁）
  await LiquidGlassWidgets.initialize();

  // 启动前恢复登录 token，决定初始页（登录页 / 主界面）
  final prefs = await SharedPreferences.getInstance();
  TokenCache.token = prefs.getString(AppConstants.authTokenKey) ?? '';

  runApp(LiquidGlassWidgets.wrap(child: const MyApp()));
}

/// 桌面端窗口配置：固定宽高比、透明圆角、无阴影
Future<void> _initDesktopWindow() async {
  await windowManager.ensureInitialized();

  // 窗口尺寸统一由 AppConstants 维护（iPhone 14 竖屏比例 390:844）。
  // 默认尺寸 = 最小尺寸 390×844（不能再缩小）。
  final Size defaultSize = AppConstants.windowMinSize;
  final Size minSize = AppConstants.windowMinSize;
  final Size maxSize = AppConstants.windowMaxSize;

  // 窗口选项
  final windowOptions = WindowOptions(
    size: defaultSize,
    center: true,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    // 隐藏 macOS 系统自绘的交通灯按钮，避免与自绘标题栏按钮重叠
    windowButtonVisibility: false,
    minimumSize: minSize,
    maximumSize: maxSize,
  );

  // 等待窗口显示
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  // 原生宽高比约束：macOS/Windows 拖拽过程中实时锁比例
  await windowManager.setAspectRatio(AppConstants.windowAspectRatio);

  // 透明圆角窗口：关闭系统矩形阴影，窗口轮廓完全由 Flutter 内容圆角决定
  await windowManager.setHasShadow(false);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'VibeScene',
      debugShowCheckedModeBanner: false,
      initialRoute: AppPages.initial,
      getPages: AppPages.routes,
      // 全局基础设施（网络层 / 登录态 / 页面控制器）在 app 启动时注册
      initialBinding: RootBinding(),
      // 路由观察者：根页面据此感知被二级页面（如登录页）覆盖 → 暂停视频
      navigatorObservers: [appRouteObserver],
      theme: ThemeData(
        // 品牌主色 · 戏浪蓝：导航栏、按钮、选中状态
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        // 极光白 · 清爽界面
        scaffoldBackgroundColor: AppColors.lightBackground,
      ),
    );
  }
}
