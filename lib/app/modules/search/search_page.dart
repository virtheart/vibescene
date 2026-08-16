import 'package:flutter/material.dart';
import 'package:get/get.dart';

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
              // 当前搜索范围提示
              Obx(
                () => Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '搜索范围：${controller.scope.value.label}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.black54,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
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
