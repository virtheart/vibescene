import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'search_controller.dart' as search;

/// 搜索页面：搜索激活时显示。
/// 目前为占位页（无数据源），后续接入真实搜索结果。
class SearchPage extends GetView<search.SearchController> {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off, size: 48, color: Colors.black38),
              const SizedBox(height: 12),
              Text(
                controller.query.value.isEmpty
                    ? '输入关键词，搜索你感兴趣的内容'
                    : '未找到与“${controller.query.value}”相关的内容',
                style: const TextStyle(fontSize: 16, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
