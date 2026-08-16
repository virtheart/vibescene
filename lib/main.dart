import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'app/core/app_constants.dart';
import 'app/core/theme/app_colors.dart';
import 'app/routes/app_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 窗口配置仅桌面端生效；移动端跳过（window_manager 无移动端实现）
  if (AppConstants.isDesktop) {
    await _initDesktopWindow();
  }

  // 初始化液态玻璃渲染器（预热 Shader，避免首屏闪烁）
  await LiquidGlassWidgets.initialize();

  runApp(LiquidGlassWidgets.wrap(child: const MyApp()));
}

/// 桌面端窗口配置：固定宽高比、透明圆角、无阴影
Future<void> _initDesktopWindow() async {
  await windowManager.ensureInitialized();

  // 固定宽高比（iPhone 14 比例）
  const double aspectRatio = 390 / 844; // ≈ 0.462

  // 默认窗口尺寸：宽度 362，高度按比例换算并取整，不出现小数点。
  // 注：362/364/360 换算后均非整数（362→783.4、364→787.7、360→779.1），
  //     360 最接近整数（偏差 0.08px）；这里按首选 362 → 783。
  const double defaultWidth = 362;
  final Size defaultSize = Size(
    defaultWidth,
    (defaultWidth / aspectRatio).roundToDouble(),
  );

  // 最小/最大尺寸由比例推导，保证与比例严格一致
  final Size minSize = Size(300, (300 / aspectRatio).roundToDouble()); // 649
  final Size maxSize = Size(800, (800 / aspectRatio).roundToDouble()); // 1731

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
  await windowManager.setAspectRatio(aspectRatio);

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
      theme: ThemeData(
        // 品牌主色 · 戏浪蓝：导航栏、按钮、选中状态
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        // 极光白 · 清爽界面
        scaffoldBackgroundColor: AppColors.lightBackground,
      ),
    );
  }
}
