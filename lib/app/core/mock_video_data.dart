import 'package:flutter/material.dart';

/// 视频元数据（测试 mock）：作者 / 标签 / 文案 / 互动数据等
class VideoMeta {
  const VideoMeta({
    required this.author,
    required this.tags,
    required this.caption,
    required this.date,
    required this.likes,
    required this.comments,
    required this.collects,
    required this.isDrama,
    this.episodes,
    this.tallCover = false,
  });

  /// 作者名（显示时加 @ 前缀）
  final String author;

  /// 标签：短视频为内容标签（美女/紧身衣…），短剧为题材（玄幻/穿越/第X季）
  final List<String> tags;

  /// 文案
  final String caption;

  /// 发布日期
  final String date;

  /// 点赞数
  final int likes;

  /// 评论数
  final int comments;

  /// 收藏数
  final int collects;

  /// 是否短剧（短剧题材标签放第一行）
  final bool isDrama;

  /// 短剧总集数
  final int? episodes;

  /// 宫格封面是否竖屏 9:16（否则 16:9）
  final bool tallCover;
}

/// 测试视频 mock 数据：按资源路径索引
abstract final class MockVideoData {
  static final Map<String, VideoMeta> _byAsset = {
    'assets/videos/home_01.mp4': const VideoMeta(
      author: '小鹿乱撞',
      tags: ['美女', '紧身衣', '黑丝', '连衣裙'],
      caption:
          '今日份穿搭分享！这条连衣裙真的绝了，搭配黑丝气质直接拉满，走在路上回头率超高，姐妹们赶紧冲，链接放在评论区置顶啦，记得点赞收藏不迷路！',
      date: '2026-08-12',
      likes: 112000000,
      comments: 45600,
      collects: 890,
      isDrama: false,
      tallCover: true,
    ),
    'assets/videos/home_02.mp4': const VideoMeta(
      author: '深夜食堂老王',
      tags: ['美食', '探店', '深夜放毒'],
      caption: '凌晨两点的炒粉摊，锅气十足！',
      date: '2026-08-10',
      likes: 12340000,
      comments: 999,
      collects: 1500,
      isDrama: false,
    ),
    'assets/videos/home_03.mp4': const VideoMeta(
      author: '旅行日记本',
      tags: ['旅行', '川西', '自驾'],
      caption: '川西小环线三天两晚攻略，雪山湖泊一次看够，沿途住宿加油点位全整理好了，收藏这份攻略说走就走！',
      date: '2026-08-08',
      likes: 89000000,
      comments: 1234567,
      collects: 999,
      isDrama: false,
      tallCover: true,
    ),
    'assets/videos/home_04.mp4': const VideoMeta(
      author: '阿柴日常',
      tags: ['萌宠', '柴犬', '搞笑'],
      caption: '柴犬第一次看见镜子里的自己',
      date: '2026-08-05',
      likes: 999,
      comments: 56,
      collects: 1000,
      isDrama: false,
    ),
    'assets/videos/theater_live_01.mp4': const VideoMeta(
      author: '山野剧场',
      tags: ['玄幻', '穿越', '第2季'],
      caption:
          '废柴少爷意外觉醒上古神脉，从此一路逆袭打脸！家族大比惊艳全场，昔日嘲讽他的族人悔不当初，第二季热血回归，每天中午十二点更新两集！',
      date: '2026-08-11',
      likes: 678900000,
      comments: 890000,
      collects: 4500000,
      isDrama: true,
      episodes: 24,
      tallCover: false,
    ),
    'assets/videos/theater_live_02.mp4': const VideoMeta(
      author: '星河短剧',
      tags: ['都市', '甜宠', '第1季'],
      caption: '闪婚老公竟是隐藏大佬，甜宠日常高能不断！',
      date: '2026-08-06',
      likes: 45000000,
      comments: 67890,
      collects: 88888,
      isDrama: true,
      episodes: 16,
    ),
    'assets/videos/theater_anime_01.mp4': const VideoMeta(
      author: '星辰动漫',
      tags: ['玄幻', '漫剧', '第1季'],
      caption:
          '少年偶得上古神龙传承，从边陲小城一路杀向九霄大陆！漫剧版每周三周六双更，第一季全36集热血呈现，龙吟一响，黄金万两！',
      date: '2026-08-09',
      likes: 234000000,
      comments: 234000,
      collects: 980000,
      isDrama: true,
      episodes: 36,
      tallCover: true,
    ),
    'assets/videos/theater_anime_02.mp4': const VideoMeta(
      author: '月下工坊',
      tags: ['悬疑', '漫剧', '第1季'],
      caption: '午夜十二点的便利店，店员从不抬头看客人。',
      date: '2026-08-01',
      likes: 15000000,
      comments: 45000,
      collects: 30000,
      isDrama: true,
      episodes: 12,
    ),
  };

  /// 按资源路径取元数据（缺省兜底）
  static VideoMeta forAsset(String path) {
    return _byAsset[path] ??
        VideoMeta(
          author: '未知作者',
          tags: ['测试'],
          caption: path,
          date: '2026-08-17',
          likes: 0,
          comments: 0,
          collects: 0,
          isDrama: path.contains('theater'),
        );
  }

  /// 整个播放列表的元数据
  static List<VideoMeta> metas(List<String> playlist) =>
      playlist.map(forAsset).toList();

  // ── 头像 / 封面占位渐变（按索引取色，避免真实图片资源） ──

  static const List<List<Color>> _palettes = [
    [Color(0xFF667eea), Color(0xFF764ba2)],
    [Color(0xFFf093fb), Color(0xFFf5576c)],
    [Color(0xFF4facfe), Color(0xFF00f2fe)],
    [Color(0xFF43e97b), Color(0xFF38f9d7)],
    [Color(0xFFfa709a), Color(0xFFfee140)],
    [Color(0xFF30cfd0), Color(0xFF330867)],
    [Color(0xFFff9a9e), Color(0xFFfad0c4)],
    [Color(0xFFa18cd1), Color(0xFFfbc2eb)],
  ];

  static List<Color> paletteFor(int index) =>
      _palettes[index % _palettes.length];
}
