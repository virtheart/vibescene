import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/models.dart';
import '../../data/video_repository.dart';
import '../../routes/app_routes.dart';

/// Profile 页面控制器：顶部 Tab（个人 / 收藏 / 点赞）。
/// - 个人：展示登录用户信息 + 退出登录
/// - 收藏：展示收藏文件夹列表，点击进入文件夹视频宫格并播放
/// - 点赞：展示我的喜欢视频宫格，点击进入播放
class ProfileController extends GetxController {
  ProfileController({VideoRepository? repository})
      : _repository = repository ?? Get.find<VideoRepository>();

  final VideoRepository _repository;

  /// 顶部 Tab 索引：0 个人 / 1 收藏 / 2 点赞
  final RxInt tabIndex = 0.obs;

  /// 收藏文件夹列表
  final RxList<FavoriteFolder> folders = <FavoriteFolder>[].obs;

  /// 我的喜欢视频
  final RxList<VideoItem> likedItems = <VideoItem>[].obs;

  /// 加载状态
  final RxBool loadingFolders = false.obs;
  final RxBool loadingLikes = false.obs;

  // 不主动拉取：收藏 / 点赞请求在用户切到对应 Tab 时才发起（见 [changeTab]），
  // 避免启动瞬间并发请求（失败会打扰、潜在 401 触发全局跳转）。

  /// 切换顶部 Tab
  void changeTab(int index) {
    tabIndex.value = index;
    if (index == 1 && folders.isEmpty) refreshFolders();
    if (index == 2 && likedItems.isEmpty) refreshLikes();
  }

  /// 刷新全部数据
  Future<void> refreshAll() async {
    await Future.wait([refreshFolders(), refreshLikes()]);
  }

  Future<void> refreshFolders() async {
    loadingFolders.value = true;
    try {
      folders.value = await _repository.favoriteFolders();
    } catch (e) {
      folders.value = <FavoriteFolder>[];
      _toast(_errText('获取收藏夹失败', e));
    } finally {
      loadingFolders.value = false;
    }
  }

  Future<void> refreshLikes() async {
    loadingLikes.value = true;
    try {
      likedItems.value = await _repository.likeVideos();
    } catch (e) {
      likedItems.value = <VideoItem>[];
      _toast(_errText('获取点赞失败', e));
    } finally {
      loadingLikes.value = false;
    }
  }

  /// 从异常里提取可读的错误信息（Dio 会带状态码 / 响应体）
  String _errText(String prefix, Object e) {
    final detail = e.toString();
    // 只截取能说明问题的一段，避免刷屏
    final idx = detail.indexOf('HTTP status');
    final brief = idx >= 0
        ? detail.substring(idx, (idx + 60).clamp(0, detail.length))
        : detail;
    return detail.isEmpty ? prefix : '$prefix：$brief';
  }

  /// 打开某个收藏文件夹：先进宫格详情页，点某条再进播放页（滑动切换）
  void openFolder(FavoriteFolder folder) {
    Get.toNamed(
      AppRoutes.folderDetail,
      arguments: {'folderId': folder.id, 'title': folder.name},
    );
  }

  /// 打开我的喜欢视频（播放页，滑动切换）
  void openLikes() => _openPlaylist(List<VideoItem>.of(likedItems), '我的点赞');

  void _openPlaylist(List<VideoItem> items, String title) {
    if (items.isEmpty) {
      _toast('该分类暂无视频');
      return;
    }
    Get.toNamed(
      AppRoutes.playlist,
      arguments: {'items': items, 'title': title},
    );
  }

  void _toast(String msg) => Get.snackbar(
    '提示',
    msg,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: Colors.black87,
    colorText: Colors.white,
    duration: const Duration(milliseconds: 1600),
  );
}