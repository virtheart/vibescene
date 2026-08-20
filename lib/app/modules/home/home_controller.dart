import 'package:get/get.dart';

import '../../data/models.dart';
import '../../data/video_repository.dart';

/// 一个顶部 Tab 定义：展示名 + 对应分类 type_id
class TabDef {
  const TabDef(this.label, this.typeId);
  final String label;
  final int typeId;
}

/// Home 页面控制器：顶部 Tab（抖音 / 自下载 / 风景 / 录屏）对应
/// 分类 type_id（2/1/5/6），每个 Tab 拉取该分类的随机推荐视频。
class HomeController extends GetxController {
  HomeController({VideoRepository? repository})
      : _repository = repository ?? Get.find<VideoRepository>();

  final VideoRepository _repository;

  /// 预设 Tab：抖音→批量下载(2)、自下载(1)、风景(5)、录屏(6)
  static const List<TabDef> predefinedTabs = [
    TabDef('抖音', 2),
    TabDef('自下载', 1),
    TabDef('风景', 5),
    TabDef('录屏', 6),
  ];

  /// 顶部 Tab 索引（默认第一个：抖音）
  final RxInt tabIndex = 0.obs;

  /// 是否显示 Grid视图（true = Grid，false = 视频流）
  final RxBool showGridView = false.obs;

  /// 渲染用的 Tab 集合（初值为全部预设，避免 Tab 栏为空；随后按分类接口收敛）
  final Rx<List<Map<String, dynamic>>> tabs = Rx<List<Map<String, dynamic>>>(
    predefinedTabs.map((t) => {'label': t.label, 'typeId': t.typeId}).toList(),
  );

  /// 当前 Tab 的播放列表（换 Tab 即换源）
  final Rx<List<VideoItem>> _current = Rx<List<VideoItem>>(<VideoItem>[]);

  /// 当前 Tab 对应的播放列表（供 VideoFeed 绑定）
  List<VideoItem> get tabPlaylist => _current.value;

  /// 按 type_id 缓存的播放列表（切回已加载 Tab 不重复请求）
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

  /// 初始化：对接分类接口构建 Tab 集合，并加载第一个 Tab
  Future<void> _init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final cats = await _repository.categories();
      final ids = {for (final c in cats) c.id};
      // 只保留后端存在的分类（缺后端分类时回退预设全部）
      final kept = predefinedTabs.where((t) => ids.contains(t.typeId));
      tabs.value = (kept.isEmpty ? predefinedTabs : kept)
          .map((t) => {'label': t.label, 'typeId': t.typeId})
          .toList();
    } catch (_) {
      tabs.value = predefinedTabs
          .map((t) => {'label': t.label, 'typeId': t.typeId})
          .toList();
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