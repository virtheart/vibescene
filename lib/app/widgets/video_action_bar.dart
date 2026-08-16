import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/format_utils.dart';
import '../core/mock_video_data.dart';
import '../modules/root/playback_settings_controller.dart';
import 'glass_sheet.dart';

/// 右侧垂直操作栏（清屏播放开启时隐藏）：
/// - 收藏 / 评论 / 点赞（下方显示数量，格式化万/千万/亿）+ 分享
/// - 收藏、点赞可点击切换选中（图标点亮，数量 +1）
/// - 评论：弹出玻璃弹层（内容暂留空）
/// - 分享：提示暂未实现
class VideoActionBar extends StatefulWidget {
  const VideoActionBar({super.key, required this.meta});

  final VideoMeta meta;

  @override
  State<VideoActionBar> createState() => _VideoActionBarState();
}

class _VideoActionBarState extends State<VideoActionBar> {
  bool liked = false;
  bool collected = false;

  void _toggleLike() => setState(() => liked = !liked);

  void _toggleCollect() => setState(() => collected = !collected);

  void _openComments() {
    // 评论弹层：玻璃面板内容暂留空
    showGlassBottomSheet(
      context,
      child: const SizedBox(height: 280, width: double.infinity),
    );
  }

  void _share() => Get.snackbar(
        '提示',
        '暂未实现分享',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.black87,
        colorText: Colors.white,
        duration: const Duration(milliseconds: 1600),
      );

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // 清屏播放：隐藏操作栏
      if (Get.find<PlaybackSettingsController>().cleanScreen.value) {
        return const SizedBox.shrink();
      }
      return _build();
    });
  }

  Widget _build() {
    final meta = widget.meta;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 收藏
        _ActionButton(
          icon: collected ? Icons.star : Icons.star_border,
          color: collected ? Colors.amber : Colors.white,
          label: formatCount(meta.collects + (collected ? 1 : 0)),
          onTap: _toggleCollect,
        ),
        const SizedBox(height: 18),
        // 评论
        _ActionButton(
          icon: Icons.mode_comment_outlined,
          color: Colors.white,
          label: formatCount(meta.comments),
          onTap: _openComments,
        ),
        const SizedBox(height: 18),
        // 点赞
        _ActionButton(
          icon: liked ? Icons.favorite : Icons.favorite_border,
          color: liked ? Colors.redAccent : Colors.white,
          label: formatCount(meta.likes + (liked ? 1 : 0)),
          onTap: _toggleLike,
        ),
        const SizedBox(height: 18),
        // 分享（无数量）
        _ActionButton(
          icon: Icons.ios_share,
          color: Colors.white,
          onTap: _share,
        ),
      ],
    );
  }
}

/// 单个操作按钮：图标 + 可选数量
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.label,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  /// 数量标签（null 则不显示，如分享）
  final String? label;

  @override
  Widget build(BuildContext context) {
    const shadow = Shadow(color: Colors.black54, blurRadius: 6);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: color, shadows: const [shadow]),
          if (label != null) ...[
            const SizedBox(height: 4),
            Text(
              label!,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                shadows: [shadow],
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
