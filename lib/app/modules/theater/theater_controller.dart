import 'package:get/get.dart';

import '../../core/app_assets.dart';

/// Theater 页面控制器：管理顶部 Tab（真人剧 / 漫剧）与当前视频索引。
class TheaterController extends GetxController {
  /// 顶部 Tab 索引：0 = 真人剧，1 = 漫剧
  final RxInt tabIndex = 0.obs;

  /// 当前播放视频索引（由 AppVideoPlayer 回调更新）
  final RxInt videoIndex = 0.obs;

  /// 当前 Tab 对应的播放列表
  List<String> get playlist =>
      tabIndex.value == 0 ? AppAssets.theaterLiveVideos : AppAssets.theaterAnimeVideos;

  /// 切换顶部 Tab
  void changeTab(int index) {
    tabIndex.value = index;
    videoIndex.value = 0;
  }
}
