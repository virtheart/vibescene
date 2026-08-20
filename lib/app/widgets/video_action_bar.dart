import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../core/format_utils.dart';
import '../data/models.dart';
import '../data/video_repository.dart';
import '../modules/root/playback_settings_controller.dart';
import 'glass_sheet.dart';

/// 右侧垂直操作栏（清屏播放开启时隐藏）：
/// - 收藏 / 评论 / 点赞（下方显示数量）+ 分享
/// - 点赞、收藏接真实后端接口（乐观更新：点击立即切换，失败回滚）
/// - 收藏点击弹出「选择收藏夹」，支持选中已有或新建收藏夹
/// - 评论：弹出玻璃弹层（内容暂留空）；分享：提示暂未实现
class VideoActionBar extends StatefulWidget {
  const VideoActionBar({super.key, required this.item});

  final VideoItem item;

  @override
  State<VideoActionBar> createState() => _VideoActionBarState();
}

class _VideoActionBarState extends State<VideoActionBar> {
  late bool liked = widget.item.liked;
  late bool collected = widget.item.favorited;

  VideoRepository get _repository => Get.find<VideoRepository>();

  @override
  void didUpdateWidget(covariant VideoActionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 切到新视频：重置本地点赞 / 收藏状态
    if (oldWidget.item.awemeId != widget.item.awemeId) {
      liked = widget.item.liked;
      collected = widget.item.favorited;
    }
  }

  bool get _hasId => widget.item.awemeId != null && widget.item.awemeId!.isNotEmpty;

  Future<void> _toggleLike() async {
    if (!_hasId) return;
    final awemeId = widget.item.awemeId!;
    final target = !liked;
    setState(() => liked = target);
    try {
      if (target) {
        await _repository.like(awemeId);
      } else {
        await _repository.unlike(awemeId);
      }
    } catch (_) {
      // 失败回滚本地状态
      setState(() => liked = !target);
      _toast('操作失败，请重试');
    }
  }

  Future<void> _toggleCollect() async {
    if (!_hasId) return;
    if (collected) {
      // 已收藏 → 取消收藏
      try {
        await _repository.unbookmark(widget.item.awemeId!);
        if (mounted) setState(() => collected = false);
      } catch (_) {
        _toast('取消收藏失败，请重试');
      }
      return;
    }
    // 未收藏 → 选择收藏夹
    final folder = await showFavoriteFolderPicker(context);
    if (folder == null || !mounted) return;
    try {
      await _repository.addFavorite(folder.id, widget.item.awemeId!);
      if (mounted) setState(() => collected = true);
    } catch (_) {
      _toast('收藏失败，请重试');
    }
  }

  void _openComments() {
    showGlassBottomSheet(
      context,
      child: const SizedBox(height: 280, width: double.infinity),
    );
  }

  void _share() => _toast('暂未实现分享');

  void _toast(String msg) => Get.snackbar(
    '提示',
    msg,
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

  /// 带主色着色 SVG 图标：深色视频页上白色，选中态按语义变色
  Widget _svgIcon(String asset, Color color, {double size = 28}) =>
      SvgPicture.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );

  Widget _build() {
    final meta = widget.item.meta;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 收藏（选中变黄）
        _ActionButton(
          icon: _svgIcon(
            'assets/svg/ic_collect.svg',
            collected ? Colors.amber : Colors.white,
          ),
          label: formatCount(meta.collects),
          onTap: _toggleCollect,
        ),
        const SizedBox(height: 18),
        // 评论
        _ActionButton(
          icon: _svgIcon('assets/svg/ic_comment.svg', Colors.white),
          onTap: _openComments,
        ),
        const SizedBox(height: 18),
        // 点赞（选中变红）
        _ActionButton(
          icon: _svgIcon(
            'assets/svg/ic_like.svg',
            liked ? Colors.redAccent : Colors.white,
          ),
          onTap: _toggleLike,
        ),
        const SizedBox(height: 18),
        // 分享（尺寸略小，与其他元素更协调）
        _ActionButton(
          icon: _svgIcon('assets/svg/ic_share.svg', Colors.white, size: 22),
          onTap: _share,
        ),
      ],
    );
  }
}

/// 弹出「选择收藏夹」玻璃弹层；返回所选文件夹，未选择返回 null。
Future<FavoriteFolder?> showFavoriteFolderPicker(BuildContext context) async {
  final repository = Get.find<VideoRepository>();
  List<FavoriteFolder>? folders;
  try {
    folders = await repository.favoriteFolders();
  } catch (_) {
    folders = <FavoriteFolder>[];
    Get.snackbar(
      '提示',
      '获取收藏夹失败',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: Colors.black87,
      colorText: Colors.white,
      duration: const Duration(milliseconds: 1600),
    );
  }
  // 弹层前确保调用方上下文仍挂载
  if (!context.mounted) return null;

  // 新建收藏夹（输入名称）
  Future<FavoriteFolder?> createNew() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: const Color(0xFF151A2E),
        title: const Text('新建收藏夹',
            style: TextStyle(color: Colors.white, decoration: TextDecoration.none)),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextField(
              controller: controller,
              autofocus: true,
              style: const TextStyle(color: Colors.white, decoration: TextDecoration.none),
              decoration: const InputDecoration(
                hintText: '请输入收藏夹名称',
                hintStyle: TextStyle(color: Colors.white38, decoration: TextDecoration.none),
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('确定',
                style: TextStyle(color: Color(0xFF3C89E8), decoration: TextDecoration.none)),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return null;
    try {
      await repository.createFavoriteFolder(name);
      return FavoriteFolder(id: 0, name: name, cover: '', createdAt: '');
    } catch (_) {
      Get.snackbar('提示', '创建收藏夹失败',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.black87, colorText: Colors.white);
      return null;
    }
  }

  return showGlassBottomSheet<FavoriteFolder>(
    context,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('选择收藏夹',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, decoration: TextDecoration.none)),
        ),
        // 新建入口
        InkWell(
          onTap: () async {
            final nf = await createNew();
            if (nf != null && context.mounted) Navigator.pop(context, nf);
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Icon(Icons.add_circle_outline, color: Color(0xFF3C89E8), size: 22),
              SizedBox(width: 12),
              Text('新建收藏夹',
                  style: TextStyle(color: Colors.white, fontSize: 14, decoration: TextDecoration.none)),
            ]),
          ),
        ),
        const Divider(color: Colors.white12, height: 1),
        const SizedBox(height: 4),
        for (final f in folders)
          InkWell(
            onTap: () => Navigator.pop(context, f),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                const Icon(Icons.folder_outlined, color: Colors.white70, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14, decoration: TextDecoration.none)),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
}

/// 单个操作按钮：图标 + 可选数量
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.onTap, this.label});

  final Widget icon;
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
          icon,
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