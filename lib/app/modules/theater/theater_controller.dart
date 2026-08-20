import 'package:get/get.dart';

import '../../data/models.dart';
import '../../data/video_repository.dart';

/// 短剧页面控制器：顶部 Tab（电报 / Ai视频）对应分类 type_id（3/4），
/// 每个 Tab 拉取该分类的随机推荐视频。
class TheaterController extends GetxController {
  TheaterController({VideoRepository? repository})
      : _repository = repository ?? Get.find<VideoRepository>();

  final VideoRepository _repository;

  /// 预设 Tab：电报(3)、Ai视频(4)
  static const tabsConfig = [
    {'label': '电报', 'typeId': 3},
    {'label': 'Ai视频', 'typeId': 4},
  ];

  /// 顶部 Tab 索引（默认第一个：电报）
  final RxInt tabIndex = 0.obs;

  /// 是否显示 Grid视图（true = Grid，false = 视频流）
  final RxBool showGridView = false.obs;

  /// 渲染用的 Tab 集合（初值为全部预设，避免 Tab 栏为空；随后按分类接口收敛）
  final Rx<List<Map<String, dynamic>>> tabs = Rx<List<Map<String, dynamic>>>(
    List<Map<String, dynamic>>.from(tabsConfig),
  );

  /// 当前 Tab 播放列表
  final Rx<List<VideoItem>> _current = Rx<List<VideoItem>>(<VideoItem>[]);

  /// 当前 Tab 对应的播放列表（供 VideoFeed 绑定）
  List<VideoItem> get playlist => _current.value;

  /// 按 type_id 缓存的播放列表
  final Map<int, List<VideoItem>> _cache = {};

  /// 按 type_id 缓存的当前页码（分页加载用）
  final Map<int, int> _pageCache = {};

  /// 是否正在加载更多（防止重复请求）
  bool _isLoadingMore = false;

  bool _initialized = false;

  @override
  void onInit() {
    super.onInit();
    _init();
  }

  Future<void> _init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final cats = await _repository.categories();
      final ids = {for (final c in cats) c.id};
      final kept = tabsConfig.where((t) => ids.contains(t['typeId'] as int));
      tabs.value = (kept.isEmpty ? tabsConfig : kept).toList();
    } catch (_) {
      tabs.value = List<Map<String, dynamic>>.from(tabsConfig);
    }
    // 校正 tabIndex，防止超出 tabs 范围
    if (tabIndex.value >= tabs.value.length) {
      tabIndex.value = 0;
    }
    if (tabs.value.isNotEmpty) {
      await loadVideos(tabs.value[tabIndex.value]['typeId'] as int);
    }
  }

  /// 切换顶部 Tab
  Future<void> changeTab(int index) async {
    tabIndex.value = index;
    if (index < tabs.value.length) {
      await loadVideos(tabs.value[index]['typeId'] as int);
    }
  }

  /// 切换 Grid/列表视图
  void toggleViewMode() {
    showGridView.value = !showGridView.value;
  }

  /// 加载指定分类的随机视频（已缓存则直接用）
  Future<void> loadVideos(int typeId) async {
    if (_cache.containsKey(typeId)) {
      _current.value = _cache[typeId]!;
      return;
    }
    try {
      final items = await _repository.videosByType(typeId);
      _cache[typeId] = items;
      _pageCache[typeId] = 1;
      _current.value = items;
    } catch (_) {
      _current.value = <VideoItem>[];
    }
  }

  /// 加载下一页视频（播放到最后几个时调用）
  /// 返回是否还有更多数据
  Future<bool> loadMore(int typeId) async {
    if (_isLoadingMore) return false;
    _isLoadingMore = true;
    try {
      final nextPage = (_pageCache[typeId] ?? 1) + 1;
      final newItems = await _repository.videosByType(typeId, page: nextPage);
      if (newItems.isEmpty) {
        _isLoadingMore = false;
        return false;
      }
      _pageCache[typeId] = nextPage;
      // 追加到缓存和当前列表
      final existing = _cache[typeId] ?? [];
      _cache[typeId] = [...existing, ...newItems];
      _current.value = _cache[typeId]!;
      _isLoadingMore = false;
      return true;
    } catch (_) {
      _isLoadingMore = false;
      return false;
    }
  }
}