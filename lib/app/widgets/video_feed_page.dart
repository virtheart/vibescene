import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../data/models.dart';
import '../modules/root/root_controller.dart';
import 'video_feed.dart';

/// 通用全屏播放页：展示一组 [VideoItem] 的竖向翻页信息流（滑动切换下一个视频）。
///
/// 供「我的收藏」收藏夹 / 「我的点赞」进入播放使用。数据经路由 arguments 传入：
/// ```dart
/// Get.toNamed(AppRoutes.playlist, arguments: {'items': items, 'title': 'xxx'});
/// ```
class VideoFeedPage extends StatelessWidget {
  const VideoFeedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final args = (Get.arguments as Map?) ?? const {};
    final items =
        (args['items'] as List? ?? const []).whereType<VideoItem>().toList();
    final title = args['title'] as String? ?? '';
    final index = (args['index'] as num?)?.toInt() ?? 0;

    final root = Get.find<RootController>();
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Stack(
        children: [
          Positioned.fill(
            child: VideoFeed(
              playlist: items,
              initialIndex: index,
              active: true,
              muted: false,
              onLongPressSettings: root.openDrawer,
              onBoostChanged: root.setBoostActive,
              onTap: root.hideUiImmediately,
            ),
          ),
          // 顶部返回按钮 + 标题（用 Positioned 包裹，避免非定位子项导致 Stack 收缩）
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(left: 12, top: 8, right: 12),
                child: Row(
                  children: [
                    _BackButton(onTap: () => Get.back()),
                    if (title.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶部玻璃返回按钮
class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: const Icon(Icons.arrow_back_ios_new_rounded,
            color: Colors.white, size: 18),
      ),
    );
  }
}