import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models.dart';
import '../../data/video_repository.dart';
import '../../routes/app_routes.dart';
import '../../widgets/video_grid.dart';

/// 收藏夹详情页：两列宫格展示该收藏夹内视频。
/// 点击某个视频 → 进入播放页并定位到该条（滑动切换下一集）。
class FavoriteFolderPage extends StatefulWidget {
  const FavoriteFolderPage({super.key});

  @override
  State<FavoriteFolderPage> createState() => _FavoriteFolderPageState();
}

class _FavoriteFolderPageState extends State<FavoriteFolderPage> {
  final VideoRepository _repository = Get.find<VideoRepository>();
  List<VideoItem> _items = const [];
  bool _loading = true;

  int? get _folderId => (Get.arguments as Map?)?['folderId'] as int?;
  String get _title => (Get.arguments as Map?)?['title'] as String? ?? '收藏夹';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await _repository.favoriteFolderVideos(_folderId ?? 0);
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _play(int index) {
    if (_items.isEmpty) return;
    Get.toNamed(
      AppRoutes.playlist,
      arguments: {'items': _items, 'title': _title, 'index': index},
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lightBackground,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          color: Colors.black87,
          onPressed: () => Get.back(),
        ),
        title: Text(
          _title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : VideoGrid(items: _items, onTap: _play),
    );
  }
}