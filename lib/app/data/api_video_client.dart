import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../modules/auth/auth_controller.dart';
import '../routes/app_routes.dart';
import 'models.dart';

/// 登录成功返回结果
class AuthResult {
  const AuthResult({required this.token, required this.user});
  final String token;
  final Map<String, dynamic> user;
}

/// 分页视频结果
class VideoPage {
  const VideoPage({required this.base, required this.total, required this.items});
  final String base;
  final int total;
  final List<VideoItem> items;
}

/// 基于 dio 的真实后端数据源（对接 api.md 的 F2 视频库 API）。
///
/// - 所有业务请求自动携带 `Authorization: Bearer <token>`（拦截器读 [TokenCache]）。
/// - Base URL 统一为服务根地址（`/api/v1/...` 由各方法拼接）。
/// - 401 未授权时登出并跳转登录页。
class ApiVideoClient {
  ApiVideoClient({required this.baseUrl, Dio? dio})
      : dio =
            dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 30),
              ),
            ) {
    this.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = TokenCache.token;
          if (token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (e, handler) {
          // token 失效 / 未登录：仅在非登录页时清登录态并回登录页，
          // 避免后台拉取（如开屏时的收藏夹请求）401 触发 offAllNamed 拆掉整个
          // 页面树（连带释放视频播放器 / 弹层）。
          if (e.response?.statusCode == 401) {
            TokenCache.token = '';
            if (Get.isRegistered<AuthController>()) {
              Get.find<AuthController>().logout();
            }
            final current = Get.currentRoute;
            if (!current.endsWith(AppRoutes.login)) {
              Get.offAllNamed(AppRoutes.login);
            }
          }
          handler.next(e);
        },
      ),
    );
  }

  final String baseUrl;
  final Dio dio;

  /// 登录（无需携带 token）
  Future<AuthResult> login(String username, String password) async {
    final resp = await dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {'username': username, 'password': password},
    );
    final data = resp.data ?? const {};
    return AuthResult(
      token: data['token'] as String? ?? '',
      user: Map<String, dynamic>.from(data['user'] as Map? ?? const {}),
    );
  }

  /// 分类列表
  Future<List<Category>> categories() async {
    final resp = await dio.get<List<dynamic>>('/api/v1/registry/categories');
    final items = resp.data;
    if (items == null) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  /// 按分类随机取视频（首页 / 短剧信息流数据源）
  Future<VideoPage> randomVideos({int? typeId, int page = 1, int size = 20}) async {
    final resp = await dio.get<Map<String, dynamic>>(
      '/api/v1/registry/videos/random',
      queryParameters: {
        'page': page,
        'size': size,
        'type_id': ?typeId,
      },
    );
    final data = resp.data ?? const {};
    final items = (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((e) => VideoItem.fromRandom(e, baseUrl))
        .toList();
    return VideoPage(
      base: baseUrl,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      items: items,
    );
  }

  /// 我的收藏文件夹列表
  Future<List<FavoriteFolder>> favoriteFolders() async {
    final resp = await dio.get<Map<String, dynamic>>('/api/v1/favorite-folders');
    final data = resp.data ?? const {};
    final items = data['items'] as List<dynamic>? ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map((e) => FavoriteFolder.fromJson(e, baseUrl))
        .toList();
  }

  /// 新建收藏文件夹
  Future<void> createFavoriteFolder(String name) async {
    await dio.post('/api/v1/favorite-folders', data: {'name': name});
  }

  /// 删除收藏文件夹
  Future<void> deleteFavoriteFolder(int folderId) async {
    await dio.delete('/api/v1/favorite-folders/$folderId');
  }

  /// 指定收藏文件夹内的视频
  Future<VideoPage> favoriteFolderVideos(int folderId, {int page = 1, int size = 20}) async {
    final resp = await dio.get<Map<String, dynamic>>(
      '/api/v1/favorite-folders/$folderId/items',
      queryParameters: {'page': page, 'size': size},
    );
    return _parseItemList(resp.data);
  }

  /// 我的喜欢视频
  Future<VideoPage> likeVideos({int page = 1, int size = 20}) async {
    final resp = await dio.get<Map<String, dynamic>>(
      '/api/v1/like-items',
      queryParameters: {'page': page, 'size': size},
    );
    return _parseItemList(resp.data);
  }

  /// 解析收藏项 / 点赞项通用结构（无 base 字段，用 API 地址拼接代理 URL）
  VideoPage _parseItemList(Map<String, dynamic>? json) {
    final data = json ?? const {};
    final items = (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((e) => VideoItem.fromFavoriteItem(e, baseUrl))
        .toList();
    return VideoPage(
      base: baseUrl,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      items: items,
    );
  }

  /// 点赞：传入视频记录 aweme_id
  Future<void> addLike(String videoRecordId) async {
    await dio.post('/api/v1/like-items', data: {'video_record_id': videoRecordId});
  }

  /// 取消点赞：传入 aweme_id
  Future<void> removeLike(String videoRecordId) async {
    await dio.delete('/api/v1/like-items/$videoRecordId');
  }

  /// 收藏视频到文件夹
  Future<void> addFavorite(int folderId, String videoRecordId) async {
    await dio.post('/api/v1/favorite-items', data: {
      'folder_id': folderId,
      'video_record_id': videoRecordId,
    });
  }

  /// 删除收藏视频：传入单条收藏记录 id
  Future<void> removeFavorite(String itemId) async {
    await dio.delete('/api/v1/favorite-items/$itemId');
  }
}