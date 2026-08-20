import '../core/app_assets.dart';
import '../core/mock_video_data.dart';
import 'api_video_client.dart';
import 'models.dart';

/// 页面 / 播放器统一的远程数据访问接口。
///
/// 生产环境默认使用 [ApiVideoRepository]（对接 F2 视频库 API）；
/// 测试环境通过 Get 注册 [MockVideoRepository]（本地 assets）以脱离网络。
abstract class VideoRepository {
  /// 分类列表
  Future<List<Category>> categories();

  /// 按分类随机取视频（信息流数据源）
  Future<List<VideoItem>> videosByType(int typeId, {int page = 1, int size = 20});

  /// 我的收藏文件夹
  Future<List<FavoriteFolder>> favoriteFolders();

  /// 新建收藏文件夹
  Future<void> createFavoriteFolder(String name);

  /// 删除收藏文件夹
  Future<void> deleteFavoriteFolder(int folderId);

  /// 指定收藏文件夹内的视频
  Future<List<VideoItem>> favoriteFolderVideos(int folderId, {int page = 1, int size = 20});

  /// 我的喜欢视频
  Future<List<VideoItem>> likeVideos({int page = 1, int size = 20});

  /// 点赞 / 取消点赞
  Future<void> like(String awemeId);
  Future<void> unlike(String awemeId);

  /// 收藏到文件夹 / 取消收藏
  Future<void> addFavorite(int folderId, String awemeId);
  Future<void> removeFavorite(String itemId);

  /// 按视频 aweme_id 取消收藏：反查所在收藏夹的单条记录后删除
  Future<void> unbookmark(String awemeId);
}

/// 真实后端实现：基于 [ApiVideoClient]。
class ApiVideoRepository implements VideoRepository {
  ApiVideoRepository(this._client);
  final ApiVideoClient _client;

  @override
  Future<List<Category>> categories() => _client.categories();

  @override
  Future<List<VideoItem>> videosByType(int typeId, {int page = 1, int size = 20}) async {
    final pageResult = await _client.randomVideos(typeId: typeId, page: page, size: size);
    return pageResult.items;
  }

  @override
  Future<List<FavoriteFolder>> favoriteFolders() => _client.favoriteFolders();

  @override
  Future<void> createFavoriteFolder(String name) => _client.createFavoriteFolder(name);

  @override
  Future<void> deleteFavoriteFolder(int folderId) => _client.deleteFavoriteFolder(folderId);

  @override
  Future<List<VideoItem>> favoriteFolderVideos(int folderId, {int page = 1, int size = 20}) async {
    final r = await _client.favoriteFolderVideos(folderId, page: page, size: size);
    return r.items;
  }

  @override
  Future<List<VideoItem>> likeVideos({int page = 1, int size = 20}) async {
    final r = await _client.likeVideos(page: page, size: size);
    return r.items;
  }

  @override
  Future<void> like(String awemeId) => _client.addLike(awemeId);

  @override
  Future<void> unlike(String awemeId) => _client.removeLike(awemeId);

  @override
  Future<void> addFavorite(int folderId, String awemeId) => _client.addFavorite(folderId, awemeId);

  @override
  Future<void> removeFavorite(String itemId) => _client.removeFavorite(itemId);

  @override
  Future<void> unbookmark(String awemeId) async {
    // 反查各收藏夹，找到 awemeId 对应的收藏记录并删除
    final folders = await _client.favoriteFolders();
    for (final folder in folders) {
      final items = await _client.favoriteFolderVideos(folder.id);
      for (final it in items.items) {
        if (it.awemeId == awemeId && it.recordId != null) {
          await _client.removeFavorite(it.recordId!);
          return;
        }
      }
    }
  }
}

/// 本地测试替身：返回 assets 视频，脱离网络跑播放/翻页回归测试。
class MockVideoRepository implements VideoRepository {
  MockVideoRepository({this.baseItemCount = 4});

  final int baseItemCount;

  List<VideoItem> _fromAssets(List<String> assets) {
    return assets.map((asset) {
      return VideoItem(
        source: asset,
        cover: '',
        meta: MockVideoData.forAsset(asset),
        liked: false,
        favorited: false,
      );
    }).toList();
  }

  @override
  Future<List<Category>> categories() async => const [];

  @override
  Future<List<VideoItem>> videosByType(int typeId, {int page = 1, int size = 20}) async =>
      _fromAssets(AppAssets.homeVideos.take(baseItemCount).toList());

  @override
  Future<List<FavoriteFolder>> favoriteFolders() async => const [];

  @override
  Future<void> createFavoriteFolder(String name) async {}

  @override
  Future<void> deleteFavoriteFolder(int folderId) async {}

  @override
  Future<List<VideoItem>> favoriteFolderVideos(int folderId, {int page = 1, int size = 20}) async =>
      _fromAssets(AppAssets.theaterLiveVideos);

  @override
  Future<List<VideoItem>> likeVideos({int page = 1, int size = 20}) async =>
      _fromAssets(AppAssets.theaterAnimeVideos);

  @override
  Future<void> like(String awemeId) async {}
  @override
  Future<void> unlike(String awemeId) async {}
  @override
  Future<void> addFavorite(int folderId, String awemeId) async {}
  @override
  Future<void> removeFavorite(String itemId) async {}
  @override
  Future<void> unbookmark(String awemeId) async {}
}