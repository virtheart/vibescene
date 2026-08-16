import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/mock_video_data.dart';
import '../modules/root/root_controller.dart';
import 'video_action_bar.dart';
import 'video_info_overlay.dart';

/// 视频覆盖层：左下角信息栏 + 右侧操作栏，同一层级左右布局。
///
/// - 左：[VideoInfoOverlay] 占满剩余宽度（Expanded，文案自动换行不超屏）
/// - 右：[VideoActionBar] 仅显示图标列宽度，与左侧间距 [gap]
/// - 底部对齐；清屏播放或设置抽屉打开时整体隐藏
///   （抽屉关闭后恢复显示；清屏开启则保持隐藏，避免逻辑冲突）
class VideoOverlayLayer extends StatelessWidget {
  const VideoOverlayLayer({super.key, required this.meta, required this.playlistMetas});

  /// 当前播放视频元数据
  final VideoMeta meta;

  /// 当前播放列表全部元数据（详情弹层瀑布流用）
  final List<VideoMeta> playlistMetas;

  /// 左右间距（右侧仅图标宽度）
  static const double gap = 14;

  @override
  Widget build(BuildContext context) {
    final root = Get.find<RootController>();
    return Obx(() {
      // 抽屉打开时隐藏（关闭后由本 Obx 自动恢复重建显示）
      if (root.drawerVisible.value) return const SizedBox.shrink();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 左：信息栏占满剩余宽度（Expanded 约束文案换行不超出屏幕）
          Expanded(child: VideoInfoOverlay(meta: meta, playlistMetas: playlistMetas)),
          const SizedBox(width: gap),
          // 右：操作栏（仅图标列宽度），整体上移一个图标+文字高度，
          // 与左下角信息栏底部错开层次
          Padding(
            padding: const EdgeInsets.only(bottom: 52),
            child: VideoActionBar(key: ValueKey('action_${meta.author}_${meta.date}'), meta: meta),
          ),
        ],
      );
    });
  }
}
