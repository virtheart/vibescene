import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../core/theme/app_colors.dart';

/// 底部悬浮液态玻璃导航栏（iOS 26 Liquid Glass 风格，参照官方 demo）：
/// - 图标 + 文字 tab，玻璃胶囊悬浮，含展开式搜索栏
/// - 点击搜索框 → 搜索栏展开变大，tabs 折叠成圆形图标
///   （[collapsedLogoBuilder] 显示选中 tab 的图标）
/// - 选中项：灰色玻璃胶囊 + 主色（戏浪蓝）图标文字
/// - 液态玻璃质感：折射、高光（LiquidGlassSettings）
/// - 内容感知亮度：通过 [brightnessOverride] 控制浅/深外观，
///   浅色背景（如个人中心/搜索页）时图标文字自动变为黑色
///
/// 搜索状态由外部（RootController）控制：搜索激活时
/// [searchActive] 为 true，页面内容同步切换为搜索页。
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.searchActive,
    required this.onSearchToggle,
    required this.onSearchFocusChanged,
    this.brightnessOverride,
    this.onQueryChanged,
    this.onSearchSubmitted,
    this.horizontalPadding = 20,
    this.verticalPadding = 20,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// 搜索是否激活（激活时 tabs 折叠成图标、搜索框展开）
  final bool searchActive;

  /// 搜索激活/收起回调
  final ValueChanged<bool> onSearchToggle;

  /// 搜索框聚焦变化回调
  final ValueChanged<bool> onSearchFocusChanged;

  /// 内容感知亮度覆盖（浅色外观 → 黑色图标文字，深色外观 → 白色）
  final ValueListenable<Brightness>? brightnessOverride;

  /// 搜索关键词输入回调
  final ValueChanged<String>? onQueryChanged;

  /// 搜索提交回调
  final ValueChanged<String>? onSearchSubmitted;

  /// 导航栏悬浮左右边距（"始终显示"模式减半）
  final double horizontalPadding;

  /// 导航栏悬浮上下边距（"始终显示"模式底部距离减半）
  final double verticalPadding;

  /// 三个 tab 对应的 SVG 图标资源（Home / Theater / Profile）。
  /// Theater（短剧）以 [ic_video] 表示；Profile（我的）以 [ic_profile] 表示
  static const List<String> _tabAssets = [
    'assets/svg/ic_home.svg',
    'assets/svg/ic_video.svg',
    'assets/svg/ic_profile.svg',
  ];

  /// 三个 tab 文案（与 [_tabAssets] 一一对应）
  static const List<String> _tabLabels = ['首页', '短剧', '我的'];

  /// 生成带主题色着色的 tab 图标：未选中=未选中文字色，选中=主色（戏浪蓝）。
  /// SVG 是黑色剪影，用 [BlendMode.srcIn] 整体着色以跟随深浅外观 / 选中态
  static Widget _tabIcon(String asset, Color color, {double size = 24}) =>
      SvgPicture.asset(
        asset,
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );

  /// 按当前亮度构建 tab 列表（未选中色随深浅外观切换：深底白、浅底黑）
  List<GlassTab> _buildTabs(Color unselectedColor) => List<GlassTab>.generate(
    _tabLabels.length,
    (i) => GlassTab(
      label: _tabLabels[i],
      icon: _tabIcon(_tabAssets[i], unselectedColor),
      activeIcon: _tabIcon(_tabAssets[i], AppColors.primary),
    ),
  );

  /// 未提供亮度覆盖时的默认外观（深色视频页 → 白色图标文字）
  static final ValueNotifier<Brightness> _kDefaultDark =
      ValueNotifier<Brightness>(Brightness.dark);

  @override
  Widget build(BuildContext context) {
    // 监听亮度覆盖，未选中文字颜色随浅/深外观切换：
    // 浅色页面（个人中心/搜索页）→ 黑色文字，深色视频页 → 白色文字
    return ValueListenableBuilder<Brightness>(
      valueListenable: brightnessOverride ?? _kDefaultDark,
      builder: (context, brightness, _) {
        final unselectedLabelColor = brightness == Brightness.light
            ? Colors.black87
            : Colors.white.withValues(alpha: 0.85);
        return GlassTabBar.searchable(
          tabs: _buildTabs(unselectedLabelColor),
          selectedIndex: currentIndex,
          onTabSelected: onSelect,
          // 悬浮边距（左右 / 上下）：由外部控制，始终显示模式减半
          horizontalPadding: horizontalPadding,
          verticalPadding: verticalPadding,
          // 搜索激活：tabs 折叠成图标、搜索框展开（参照 Apple Music demo）
          isSearchActive: searchActive,
          searchConfig: GlassSearchBarConfig(
            hintText: '搜索…',
            onSearchToggle: onSearchToggle,
            onSearchFocusChanged: onSearchFocusChanged,
            // 折叠后显示选中 tab 的图标（参照 demo 的 collapsedLogoBuilder）
            // 折叠后显示选中 tab 的图标（SvgPicture，主色着色）
            collapsedLogoBuilder: (context) => Center(
              child: _tabIcon(
                _tabAssets[currentIndex],
                AppColors.primary,
                size: 22,
              ),
            ),
            // 搜索关键词输入 / 提交（转发给 SearchController）
            onChanged: onQueryChanged ?? (_) {},
            onSubmitted: onSearchSubmitted ?? (_) {},
          ),
          // 完整交互动效（缩放 + 光晕）
          interactionBehavior: GlassInteractionBehavior.full,
          // 内容感知亮度：浅色外观（白色背景）时未选中图标文字自动变黑，
          // 由 [brightnessOverride] 驱动（不传则跟随系统）。
          // 选中项固定为主色（戏浪蓝），浅/深背景下均可读。
          adaptiveBrightness: true,
          brightnessOverride: brightnessOverride,
          selectedIconColor: AppColors.primary,
          // 未选中图标色跟随深浅外观（浅色页黑、深色视频页白），
          // 与未选中文字色保持一致
          unselectedIconColor: unselectedLabelColor,
          selectedLabelColor: AppColors.primary,
          // tab 文字样式：去除下划线装饰，并保持与 labelFontSize 一致的字号
          // （textStyle 会覆盖 labelFontSize，必须显式带上 fontSize）
          // 颜色：未选中文字随内容感知亮度自适应（浅色页面黑色 / 深色页面白色），
          // 选中项由 selectedLabelColor（主色）覆盖。
          textStyle: TextStyle(
            decoration: TextDecoration.none,
            fontSize: 12,
            color: unselectedLabelColor,
          ),
          iconSize: 24,
          labelFontSize: 12,
          iconLabelSpacing: 0,
          barHeight: 56,
          // 选中指示器：灰色玻璃胶囊（半透明黑灰，iOS 26 液态玻璃风格）
          showIndicator: true,
          indicatorColor: Colors.black.withValues(alpha: 0.15),
          // 液态玻璃质感参数（照官方 demo）
          settings: const LiquidGlassSettings(
            glassColor: Color.fromRGBO(255, 255, 255, 0.08),
            thickness: 30,
            blur: 3,
            chromaticAberration: 0.01,
            lightAngle: GlassDefaults.lightAngle,
            lightIntensity: 0.5,
            ambientStrength: 0,
            refractiveIndex: 1.2,
            saturation: 1.2,
            specularSharpness: GlassSpecularSharpness.medium,
          ),
        );
      },
    );
  }
}
