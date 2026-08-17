import 'package:get/get.dart';

import '../../core/app_assets.dart';

/// 搜索范围：由发起搜索的页面决定
enum SearchScope {
  /// Home 发起：只搜短视频
  shortVideo('短视频'),

  /// Theater 发起：只搜短剧
  drama('短剧'),

  /// Profile 发起：综合搜索（全部内容）
  all('全部');

  const SearchScope(this.label);
  final String label;
}

/// 搜索条目（测试数据：基于两批测试视频生成）
class SearchItem {
  const SearchItem({required this.title, required this.type});

  /// 标题（由资源文件名生成，如 "home_01"）
  final String title;

  /// 类型标签（短视频 / 真人剧 / 漫剧）
  final String type;
}

/// 搜索页面控制器：管理搜索范围、关键词与搜索结果状态。
class SearchController extends GetxController {
  /// 当前搜索范围（由根页面在搜索聚焦时按当前 tab 设置）
  final Rx<SearchScope> scope = SearchScope.all.obs;

  /// 当前搜索关键词
  final RxString query = ''.obs;

  /// 搜索结果（测试数据过滤）
  final RxList<SearchItem> results = <SearchItem>[].obs;

  /// 测试搜索目录：两批视频资源
  static final List<SearchItem> _catalog = [
    for (final path in AppAssets.homeVideos)
      SearchItem(
        title: path.split('/').last.replaceAll('.mp4', ''),
        type: '短视频',
      ),
    for (final path in AppAssets.theaterLiveVideos)
      SearchItem(
        title: path.split('/').last.replaceAll('.mp4', ''),
        type: '真人剧',
      ),
    for (final path in AppAssets.theaterAnimeVideos)
      SearchItem(
        title: path.split('/').last.replaceAll('.mp4', ''),
        type: '漫剧',
      ),
  ];

  /// 设置搜索范围（聚焦时由根页面设置 / 用户在搜索页切换时调用），
  /// 切换后按新范围重新过滤当前关键词，结果即时更新。
  void setScope(SearchScope value) {
    scope.value = value;
    _filter();
  }

  /// 更新搜索关键词（由导航栏搜索框输入触发）
  void setQuery(String value) {
    query.value = value;
    _filter();
  }

  /// 提交搜索
  void submit(String value) {
    query.value = value;
    _filter();
  }

  void _filter() {
    final keyword = query.value.trim().toLowerCase();
    if (keyword.isEmpty) {
      results.clear();
      return;
    }
    results.value = _catalog
        .where((item) => item.title.toLowerCase().contains(keyword))
        .where(
          (item) => switch (scope.value) {
            SearchScope.shortVideo => item.type == '短视频',
            SearchScope.drama => item.type == '真人剧' || item.type == '漫剧',
            SearchScope.all => true,
          },
        )
        .toList();
  }
}
