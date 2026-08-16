import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/mock_video_data.dart';
import '../modules/root/playback_settings_controller.dart';
import 'video_detail_sheet.dart';

/// 左下角视频信息覆盖层（清屏播放开启时隐藏）：
/// - 第一行：短视频 @作者 / 短剧 题材标签（玄幻 · 穿越 · 第X季）
/// - 第二行：短视频 内容标签 / 短剧 @作者
/// - 第三行：文案最多两行，超出显示下箭头，点击展开详情玻璃弹层
/// - 短剧额外显示"观看完整剧集 · 全XX集 ›"玻璃卡（点击提示暂未实现）
class VideoInfoOverlay extends StatelessWidget {
  const VideoInfoOverlay({
    super.key,
    required this.meta,
    required this.playlistMetas,
  });

  final VideoMeta meta;

  /// 当前播放列表全部元数据（详情弹层瀑布流"更多"用）
  final List<VideoMeta> playlistMetas;

  /// 文案超长判断（mock：超过 40 字符视为超长显示展开箭头）
  bool get _captionOverflow => meta.caption.length > 40;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // 清屏播放：隐藏全部信息
      if (Get.find<PlaybackSettingsController>().cleanScreen.value) {
        return const SizedBox.shrink();
      }
      return _build(context);
    });
  }

  Widget _build(BuildContext context) {
    final line1 = meta.isDrama ? meta.tags.join(' · ') : '@${meta.author}';
    final line2 = meta.isDrama ? '@${meta.author}' : meta.tags.join(' · ');
    // 视频上的文字加阴影保证可读
    const shadow = Shadow(color: Colors.black54, blurRadius: 6);

    return ConstrainedBox(
      // 响应式：大窗口限宽 420，不遮挡全屏
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 第一行：单行，超出省略（外层 Expanded 约束宽度不超屏）
          Text(
            line1,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              shadows: [shadow],
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 4),
          // 第二行：右侧留白更多（padding 48），显示内容比第一行少
          Padding(
            padding: const EdgeInsets.only(right: 48),
            child: Text(
              line2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.75),
                shadows: const [shadow],
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 第三行：文案两行 + 展开箭头
          GestureDetector(
            onTap: () => showVideoDetailSheet(
              context,
              meta: meta,
              more: playlistMetas,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    meta.caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: Colors.white.withValues(alpha: 0.85),
                      shadows: const [shadow],
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                if (_captionOverflow)
                  const Icon(Icons.expand_more,
                      color: Colors.white70, size: 22),
              ],
            ),
          ),
          // 短剧：观看完整剧集玻璃卡
          if (meta.isDrama && meta.episodes != null) ...[
            const SizedBox(height: 10),
            _EpisodeCard(episodes: meta.episodes!),
          ],
        ],
      ),
    );
  }
}

/// 短剧"观看完整剧集 · 全XX集 ›"玻璃卡（与设置抽屉同背景设计）
class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({required this.episodes});

  final int episodes;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Get.snackbar(
        '提示',
        '暂未实现短剧播放页',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.black87,
        colorText: Colors.white,
        duration: const Duration(milliseconds: 1600),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.15),
                width: 0.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '观看完整剧集',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 8),
                const Text('·',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                const SizedBox(width: 8),
                Text(
                  '全$episodes集',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: Colors.white70, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
