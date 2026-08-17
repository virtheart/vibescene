import 'package:get/get.dart';

import '../../core/app_assets.dart';

/// Home 页面控制器
class HomeController extends GetxController {
  /// 顶部 Tab 索引：0 = 关注，1 = 同城，2 = 推荐（默认进入推荐）
  final RxInt tabIndex = 2.obs;

  /// 当前播放视频索引（由 AppVideoPlayer 回调更新，驱动信息栏/操作栏联动）
  final RxInt videoIndex = 0.obs;

  /// 三个 Tab 对应的播放列表。
  /// 当前为同一份 mock 视频、用不同排序模拟"不同内容"，让 Tab 切换有可见的
  /// 内容变化；接入真实接口后，这里替换为各 Tab 的独立数据源即可。
  /// 用稳定引用（初始化一次），避免 [VideoFeed] 因引用变动而误触发重建。
  final List<String> _recommendPlaylist = List.of(AppAssets.homeVideos);
  final List<String> _followPlaylist = List.of(AppAssets.homeVideos.reversed);
  final List<String> _nearbyPlaylist = _reorderNearby(AppAssets.homeVideos);

  /// 同城：奇偶位重排（先取偶数索引、再取奇数索引），与推荐顺序明显不同
  static List<String> _reorderNearby(List<String> src) {
    final result = <String>[];
    for (var i = 0; i < src.length; i += 2) {
      result.add(src[i]);
    }
    for (var i = 1; i < src.length; i += 2) {
      result.add(src[i]);
    }
    return result;
  }

  /// 当前 Tab 对应的播放列表（供 [VideoFeed] 绑定，切 Tab 即换源）
  List<String> get tabPlaylist {
    switch (tabIndex.value) {
      case 0:
        return _followPlaylist;
      case 1:
        return _nearbyPlaylist;
      default:
        return _recommendPlaylist;
    }
  }

  /// 切换顶部 Tab
  void changeTab(int index) {
    tabIndex.value = index;
    videoIndex.value = 0;
  }
}
