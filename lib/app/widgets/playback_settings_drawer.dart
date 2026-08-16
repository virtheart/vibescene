import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../core/theme/app_colors.dart';
import '../modules/root/playback_settings_controller.dart';

/// 播放设置抽屉：长按屏幕 1 秒后从底部滑出。
///
/// - 全屏透明感应层（点击关闭，无灰黑遮罩）
/// - 高斯模糊透明玻璃面板，左右与底部留边距（与底部导航栏一致），
///   大窗口限宽居中（响应式）
/// - 自动连续播放 / 清屏播放：液态玻璃开关（GlassSwitch）
/// - 播放速度 / 画面显示：液态玻璃 Tab（GlassTabBar.inline，白色文字）
class PlaybackSettingsDrawer extends StatelessWidget {
  const PlaybackSettingsDrawer({super.key, required this.onClose});

  /// 关闭回调（点击面板外区域触发）
  final VoidCallback onClose;

  PlaybackSettingsController get controller =>
      Get.find<PlaybackSettingsController>();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // 点击面板外区域关闭抽屉（透明，无遮罩变暗）
      behavior: HitTestBehavior.translucent,
      onTap: onClose,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: GestureDetector(
          onTap: () {}, // 拦截面板内点击，避免冒泡关闭
          child: Padding(
            // 左右与底部边距：与底部导航栏悬浮边距一致（缩小一半）
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            child: ConstrainedBox(
              // 响应式：大窗口限宽 460，避免面板过宽
              // 注意：不能再用 Center 包裹（Center 会撑满可用空间，
              // 使外层 Align.bottomCenter 失效，面板被顶到屏幕中间）
              constraints: const BoxConstraints(maxWidth: 460),
              child: _buildPanel(),
            ),
          ),
        ),
      ),
    );
  }

  /// 高斯模糊透明玻璃面板
  Widget _buildPanel() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.15),
              width: 0.5,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 自动连续播放 + 液态玻璃开关
              Row(
                children: [
                  const Icon(Icons.auto_mode,
                      color: Colors.white70, size: 20),
                  const SizedBox(width: 10),
                  const Text(
                    '自动连续播放',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  Obx(
                    () => GlassSwitch(
                      value: controller.autoAdvance.value,
                      onChanged: controller.setAutoAdvance,
                      activeColor: AppColors.primary,
                      // 关闭态轨道：半透明白（与速度选项未选中观感一致，非灰色）
                      inactiveColor: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 清屏播放 + 液态玻璃开关
              Row(
                children: [
                  const Icon(Icons.hide_image_outlined,
                      color: Colors.white70, size: 20),
                  const SizedBox(width: 10),
                  const Text(
                    '清屏播放',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  Obx(
                    () => GlassSwitch(
                      value: controller.cleanScreen.value,
                      onChanged: controller.setCleanScreen,
                      activeColor: AppColors.primary,
                      inactiveColor: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 始终显示底部导航栏 + 液态玻璃开关
              Row(
                children: [
                  const Icon(Icons.stay_current_landscape,
                      color: Colors.white70, size: 20),
                  const SizedBox(width: 10),
                  const Text(
                    '始终显示底部导航栏',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  Obx(
                    () => GlassSwitch(
                      value: controller.alwaysShowNavBar.value,
                      onChanged: controller.setAlwaysShowNavBar,
                      activeColor: AppColors.primary,
                      inactiveColor: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // 播放速度：液态玻璃 Tab（全部白色文字）
              const _PanelLabel(icon: Icons.speed, label: '播放速度'),
              const SizedBox(height: 10),
              Obx(() {
                final options = PlaybackSettingsController.speedOptions;
                final current = controller.speed.value;
                return _GlassOptionTabs(
                  tabs: [
                    for (final s in options)
                      GlassTab(
                          label: PlaybackSettingsController.speedLabel(s)),
                  ],
                  selectedIndex: options.contains(current)
                      ? options.indexOf(current)
                      : options.indexOf(1.0),
                  onSelected: (i) => controller.setSpeed(options[i]),
                );
              }),
              const SizedBox(height: 18),
              // 画面显示：充满屏幕 / 原始比例
              const _PanelLabel(icon: Icons.aspect_ratio, label: '画面显示'),
              const SizedBox(height: 10),
              Obx(() {
                const options = PlaybackFit.values;
                final current = controller.fitMode.value;
                return _GlassOptionTabs(
                  tabs: [
                    for (final f in options) GlassTab(label: f.label),
                  ],
                  selectedIndex: options.indexOf(current),
                  onSelected: (i) => controller.setFitMode(options[i]),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

/// 面板小节标题
class _PanelLabel extends StatelessWidget {
  const _PanelLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }
}

/// 液态玻璃选项 Tab：与底部导航栏同风格，文字全白（选中/未选中）
class _GlassOptionTabs extends StatelessWidget {
  const _GlassOptionTabs({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<GlassTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return GlassTabBar.inline(
      tabs: tabs,
      selectedIndex: selectedIndex,
      onTabSelected: onSelected,
      barHeight: 40,
      labelFontSize: 13,
      iconLabelSpacing: 0,
      // 全部白色文字（选中/未选中），适配深色玻璃面板
      selectedLabelColor: Colors.white,
      unselectedLabelColor: Colors.white.withValues(alpha: 0.85),
      textStyle: const TextStyle(
        decoration: TextDecoration.none,
        fontSize: 13,
        color: Colors.white,
      ),
      indicatorColor: Colors.white.withValues(alpha: 0.18),
      // 液态玻璃质感：与底部导航栏同款参数（折射/厚度/高光/色散）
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
  }
}
