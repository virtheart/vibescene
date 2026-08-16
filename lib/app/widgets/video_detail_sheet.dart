import 'package:flutter/material.dart';

import '../core/format_utils.dart';
import '../core/mock_video_data.dart';
import 'glass_sheet.dart';

/// 视频详情弹层：点击左下角文案展开箭头弹出。
///
/// - 第一行：居中胶囊标签（题材 / 内容标签）
/// - 第二行：用户信息（头像 · 用户名 · 已关注 左右排列）
/// - 第三行：完整文案
/// - 发布日期
/// - 两列瀑布流"更多短视频"：封面（16:9 / 9:16）+ 文案两行省略 + 用户行（头像用户名 / 爱心数量）
void showVideoDetailSheet(
  BuildContext context, {
  required VideoMeta meta,
  required List<VideoMeta> more,
}) {
  showGlassBottomSheet(
    context,
    child: _DetailContent(meta: meta, more: more),
  );
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({required this.meta, required this.more});

  final VideoMeta meta;
  final List<VideoMeta> more;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一行：居中胶囊标签
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white24, width: 0.5),
              ),
              child: Text(
                meta.tags.join(' · '),
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 第二行：用户信息（头像 用户名 · 已关注）
          Row(
            children: [
              _Avatar(size: 32, index: meta.author.hashCode),
              const SizedBox(width: 10),
              Text(
                '@${meta.author}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: 16),
              const Text('·',
                  style: TextStyle(color: Colors.white38, fontSize: 13)),
              const SizedBox(width: 16),
              const Text(
                '已关注',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white54,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 第三行：完整文案
          Text(
            meta.caption,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Colors.white70,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          // 发布日期
          Text(
            '发布于 ${meta.date}',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white38,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 18),
          // 两列瀑布流：更多短视频
          _MasonryGrid(items: more),
        ],
      ),
    );
  }
}

/// 两列瀑布流宫格：封面高度随比例（16:9 / 9:16）自然错落
class _MasonryGrid extends StatelessWidget {
  const _MasonryGrid({required this.items});

  final List<VideoMeta> items;

  @override
  Widget build(BuildContext context) {
    final left = <int>[];
    final right = <int>[];
    for (var i = 0; i < items.length; i++) {
      (i.isEven ? left : right).add(i);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: [for (final i in left) _Cell(item: items[i], index: i)])),
        const SizedBox(width: 10),
        Expanded(child: Column(children: [for (final i in right) _Cell(item: items[i], index: i)])),
      ],
    );
  }
}

/// 瀑布流单元格：封面 + 文案（两行省略）+ 用户行（头像用户名 / 爱心数量）
class _Cell extends StatelessWidget {
  const _Cell({required this.item, required this.index});

  final VideoMeta item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final palette = MockVideoData.paletteFor(index);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 封面：按视频比例 9:16 / 16:9（渐变占位 + 播放角标）
          AspectRatio(
            aspectRatio: item.tallCover ? 9 / 16 : 16 / 9,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: Icon(Icons.play_circle_outline,
                    color: Colors.white54, size: 32),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 文案：最多两行超出省略
          Text(
            item.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.white,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 4),
          // 用户行：左头像+用户名，右爱心+数量
          Row(
            children: [
              _Avatar(size: 16, index: index),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white54,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const Icon(Icons.favorite, size: 12, color: Colors.redAccent),
              const SizedBox(width: 3),
              Text(
                formatCount(item.likes),
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white54,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 渐变占位头像
class _Avatar extends StatelessWidget {
  const _Avatar({required this.size, required this.index});

  final double size;
  final int index;

  @override
  Widget build(BuildContext context) {
    final palette = MockVideoData.paletteFor(index);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          'V',
          style: TextStyle(
            fontSize: size * 0.45,
            fontWeight: FontWeight.bold,
            color: Colors.white.withValues(alpha: 0.9),
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}
