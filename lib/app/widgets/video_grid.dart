import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/mock_video_data.dart';
import '../data/models.dart';

/// 通用的两列视频宫格：展示封面缩略图 + 一行文案。
/// 封面优先加载网络图，加载失败 / 无封面时用渐变占位。
class VideoGrid extends StatelessWidget {
  const VideoGrid({
    super.key,
    required this.items,
    this.onTap,
    this.onLoadMore,
  });

  final List<VideoItem> items;
  final ValueChanged<int>? onTap;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          '暂无内容',
          style: TextStyle(
            color: Colors.black45,
            fontSize: 14,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        // 滚动到底部附近时触发加载更多
        if (notification is ScrollUpdateNotification &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 200) {
          onLoadMore?.call();
        }
        return false;
      },
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final palette = MockVideoData.paletteFor(index);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap?.call(index),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 封面
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: double.infinity,
                      color: palette.first.withValues(alpha: 0.18),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _cover(item, palette),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.35),
                                ],
                              ),
                            ),
                          ),
                          // 底部右下角播放角标
                          const Positioned(
                            right: 8,
                            bottom: 8,
                            child: Icon(
                              Icons.play_circle_outline,
                              color: Colors.white70,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // 文案：一行省略
                Text(
                  item.meta.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.black87,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _cover(VideoItem item, List<Color> palette) {
    if (item.cover.isEmpty) {
      // 无封面：渐变占位 + 播放图标
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: palette,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: Icon(Icons.movie_outlined, color: Colors.white54, size: 32),
        ),
      );
    }
    return Image.network(
      item.cover,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: palette,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 30),
        ),
      ),
    );
  }
}

/// 高斯模糊背景（供宫格页顶部标题等使用）
class BlurSurface extends StatelessWidget {
  const BlurSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          color: Colors.white.withValues(alpha: 0.12),
          child: child,
        ),
      ),
    );
  }
}