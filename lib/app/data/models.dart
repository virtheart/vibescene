import '../core/mock_video_data.dart';
import '../modules/auth/auth_controller.dart';

/// 通过文件代理接口构建完整 URL（符合 api.md 第 7 节）。
/// 已是完整 URL（以 http 开头）时原样返回。
/// 代理格式：{apiBase}/api/v1/proxy/file?path=<相对路径>&token=<TOKEN>
String buildResourceUrl(String apiBase, String path) {
  if (path.startsWith('http')) return path;
  final baseClean = apiBase.endsWith('/') ? apiBase.substring(0, apiBase.length - 1) : apiBase;
  final encodedPath = Uri.encodeComponent(path);
  final token = TokenCache.token;
  return '$baseClean/api/v1/proxy/file?path=$encodedPath&token=$token';
}

/// 视频分类（对应 `/api/v1/registry/categories`）
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.nasUrl,
    required this.count,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    nasUrl: json['nas_url'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
  );

  final int id;
  final String name;
  final String nasUrl;
  final int count;
}

/// 一条可播放的视频记录：既有显示的元数据（[meta]），也带播放/封面地址与
/// 点赞、收藏状态。作为信息流与网格播放的通用数据载体。
class VideoItem {
  const VideoItem({
    required this.source,
    required this.cover,
    required this.meta,
    this.awemeId,
    this.liked = false,
    this.favorited = false,
    this.recordId,
  });

  /// 完整可播放地址（或本地资源路径，测试用）
  final String source;

  /// 完整封面地址（为空表示无封面，用占位渐变）
  final String cover;

  /// 展示元数据
  final VideoMeta meta;

  /// 视频记录 aweme_id（点赞/收藏接口用）
  final String? awemeId;

  /// 单条收藏记录 id（取消收藏时用）
  final String? recordId;

  /// 当前用户是否已点赞
  final bool liked;

  /// 当前用户是否已收藏
  final bool favorited;

  /// 随机视频列表项 → [VideoItem]
  factory VideoItem.fromRandom(Map<String, dynamic> json, String base) {
    final coverPath = json['cover'] as String? ?? '';
    final playPath = json['video_play_addr'] as String? ?? coverPath;
    return VideoItem(
      source: buildResourceUrl(base, playPath),
      cover: buildResourceUrl(base, coverPath),
      recordId: (json['id'] as num?)?.toString(),
      awemeId: json['aweme_id'] as String?,
      liked: json['liked'] as bool? ?? false,
      favorited: json['favorited'] as bool? ?? false,
      meta: VideoMeta(
        author: json['nickname'] as String? ?? '',
        tags: _tagsOf(json),
        caption: json['desc'] as String? ?? '',
        date: json['create_time'] as String? ?? '',
        likes: 0,
        comments: 0,
        collects: 0,
        isDrama: _isDramaOf(json),
      ),
    );
  }

  /// 收藏项 / 点赞项 → [VideoItem]。
  /// 收藏/点赞列表只返回封面路径（无视频播放地址），这里按同为 mp4 的约定
  /// 把封面路径的图片后缀换成 `.mp4` 作为播放地址（最佳努力，后端不返回
  /// 播放地址时的兜底）。
  factory VideoItem.fromFavoriteItem(Map<String, dynamic> json, String base) {
    final coverPath = json['cover'] as String? ?? '';
    final videoPath = coverPath.replaceAll(
      RegExp(r'\.(jpg|jpeg|png|webp|gif)$'),
      '.mp4',
    );
    return VideoItem(
      source: buildResourceUrl(base, videoPath),
      cover: buildResourceUrl(base, coverPath),
      recordId: (json['id'] as num?)?.toString(),
      awemeId: json['video_record_id'] as String?,
      liked: json['liked'] as bool? ?? false,
      favorited: json['favorited'] as bool? ?? false,
      meta: VideoMeta(
        author: '',
        tags: const [],
        caption: json['name'] as String? ?? '',
        date: json['created_at'] as String? ?? '',
        likes: 0,
        comments: 0,
        collects: 0,
        isDrama: false,
      ),
    );
  }

  static List<String> _tagsOf(Map<String, dynamic> json) {
    final name = json['type_name'] as String?;
    return name == null || name.isEmpty ? const [] : [name];
  }

  static bool _isDramaOf(Map<String, dynamic> json) {
    final name = (json['type_name'] as String?) ?? '';
    // 电报 / Ai视频 归类为「短剧」（Raw 页展示），其余作短视频
    return name.contains('电报') || name.contains('Ai');
  }
}

/// 收藏文件夹（对应 `/api/v1/favorite-folders`）
class FavoriteFolder {
  const FavoriteFolder({
    required this.id,
    required this.name,
    required this.cover,
    required this.createdAt,
  });

  factory FavoriteFolder.fromJson(Map<String, dynamic> json, String base) {
    final coverPath = json['cover'] as String? ?? '';
    return FavoriteFolder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      cover: coverPath.isEmpty ? '' : buildResourceUrl(base, coverPath),
      createdAt: json['created_at'] as String? ?? '',
    );
  }

  final int id;
  final String name;
  final String cover;
  final String createdAt;
}