import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'search_controller.dart' as search;

/// 搜索页面：搜索框聚焦时覆盖在主内容之上。
/// 按发起页面的范围（短视频 / 短剧 / 综合）过滤测试目录并展示结果。
class SearchPage extends GetView<search.SearchController> {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 浅色背景（导航栏内容感知亮度同步切换为黑色图标文字）
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 搜索范围下拉菜单（与首页左上角菜单同款玻璃交互）：
              // 点击展开，可切换 全部 / 短视频 / 短剧
              const _SearchScopeMenu(),
              const SizedBox(height: 16),
              Expanded(
                child: Obx(() {
                  final results = controller.results;
                  if (controller.query.value.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search, size: 48, color: Colors.black26),
                          SizedBox(height: 12),
                          Text(
                            '输入关键词，搜索你感兴趣的内容',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.black54,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  if (results.isEmpty) {
                    return Center(
                      child: Text(
                        '未找到与“${controller.query.value}”相关的内容',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.black54,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final item = results[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.type == '短视频'
                                  ? Icons.play_circle_outline
                                  : Icons.movie_outlined,
                              size: 22,
                              color: Colors.black45,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.title,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: Colors.black87,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                            Text(
                              item.type,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black45,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 搜索范围下拉菜单：与首页左上角菜单同款玻璃交互（GlassMenu）。
/// 浅色背景玻璃参数，点击展开切换 全部 / 短视频 / 短剧。
const LiquidGlassSettings _searchGlass = LiquidGlassSettings(
  glassColor: Color.fromRGBO(255, 255, 255, 0.75),
  thickness: 20,
  blur: 2.5,
  chromaticAberration: 0.01,
  lightAngle: GlassDefaults.lightAngle,
  lightIntensity: 0.4,
  ambientStrength: 0,
  refractiveIndex: 1.2,
  saturation: 1.1,
  specularSharpness: GlassSpecularSharpness.medium,
);

class _SearchScopeMenu extends StatelessWidget {
  const _SearchScopeMenu();

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<search.SearchController>();
    return Obx(() {
      final scope = controller.scope.value;
      return GlassMenu(
        menuWidth: 168,
        menuBorderRadius: 24,
        quality: GlassQuality.premium,
        settings: _searchGlass,
        triggerBuilder: (context, toggleMenu) => GestureDetector(
          onTap: toggleMenu,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  scope.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: Colors.black54,
                ),
              ],
            ),
          ),
        ),
        items: [
          for (final s in search.SearchScope.values)
            GlassMenuItem(
              title: s.label,
              icon: Icon(_scopeIcon(s), size: 18, color: Colors.black87),
              iconColor: Colors.black87,
              titleStyle: const TextStyle(
                color: Colors.black87,
                fontSize: 15,
                decoration: TextDecoration.none,
              ),
              onTap: () => controller.setScope(s),
            ),
        ],
      );
    });
  }

  static IconData _scopeIcon(search.SearchScope scope) => switch (scope) {
    search.SearchScope.all => Icons.apps_rounded,
    search.SearchScope.shortVideo => Icons.play_circle_outline,
    search.SearchScope.drama => Icons.movie_outlined,
  };
}
