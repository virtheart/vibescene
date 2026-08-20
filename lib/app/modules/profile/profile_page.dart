import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models.dart';
import '../../routes/app_routes.dart';
import '../../widgets/video_grid.dart';
import '../auth/auth_controller.dart';
import 'profile_controller.dart';

/// Profile 个人中心页面：顶部 Tab（个人 / 收藏 / 点赞）。
///
/// 浅色背景（极光白），导航栏自动切换为黑色图标文字（浅色外观）。
class ProfilePage extends GetView<ProfileController> {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final topSafe = MediaQuery.of(context).padding.top;
    final chromeCenter = topSafe + (AppConstants.isDesktop ? 48.0 : 24.0);
    return Scaffold(
      backgroundColor: AppColors.lightBackground,
      body: Stack(
        children: [
          // 主体随 Tab 切换
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(top: chromeCenter + 24),
                child: Obx(
                  () => IndexedStack(
                    index: controller.tabIndex.value,
                    children: const [
                      ProfileInfoTab(),
                      FoldersTab(),
                      LikesTab(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 顶部 Tab 悬浮
          Positioned(
            top: chromeCenter - 20,
            left: 0,
            right: 0,
            child: Center(
              child: Obx(
                () => ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.5,
                  ),
                  child: GlassTabBar.inline(
                    tabs: const [
                      GlassTab(label: '个人'),
                      GlassTab(label: '收藏'),
                      GlassTab(label: '点赞'),
                    ],
                    selectedIndex: controller.tabIndex.value,
                    onTabSelected: controller.changeTab,
                    barHeight: 40,
                    labelFontSize: 13,
                    iconLabelSpacing: 0,
                    selectedLabelColor: AppColors.primary,
                    unselectedLabelColor: Colors.black54,
                    textStyle: const TextStyle(
                      decoration: TextDecoration.none,
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                    indicatorColor: Colors.black.withValues(alpha: 0.1),
                    settings: const LiquidGlassSettings(
                      glassColor: Color.fromRGBO(255, 255, 255, 0.6),
                      thickness: 30,
                      blur: 3,
                      chromaticAberration: 0.01,
                      lightAngle: GlassDefaults.lightAngle,
                      lightIntensity: 0.5,
                      ambientStrength: 0,
                      refractiveIndex: 1.2,
                      saturation: 1.2,
                      specularSharpness: GlassSpecularSharpness.medium,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 个人 Tab：头像 + 用户名 + 退出登录
class ProfileInfoTab extends StatelessWidget {
  const ProfileInfoTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthController>();
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 头像占位渐变
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.brandGradient,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: Icon(Icons.person, color: Colors.white, size: 44),
            ),
          ),
          const SizedBox(height: 16),
          Obx(
            () => Text(
              (auth.user['username'] as String?) ?? '未登录',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '欢迎来到 VibeScene',
            style: TextStyle(
              fontSize: 13,
              color: Colors.black45,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 32),
          // 退出登录
          FilledButton(
            onPressed: () async {
              await auth.logout();
              Get.offAllNamed(AppRoutes.login);
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
            ),
            child: const Text(
              '退出登录',
              style: TextStyle(fontSize: 15, decoration: TextDecoration.none),
            ),
          ),
        ],
      ),
    );
  }
}

/// 收藏 Tab：收藏文件夹列表（两列宫格）
class FoldersTab extends GetView<ProfileController> {
  const FoldersTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      if (c.loadingFolders.value && c.folders.isEmpty) {
        return const Center(child: CircularProgressIndicator(color: AppColors.primary));
      }
      if (c.folders.isEmpty) {
        return const Center(
          child: Text(
            '暂无收藏夹',
            style: TextStyle(color: Colors.black38, fontSize: 14, decoration: TextDecoration.none),
          ),
        );
      }
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.0,
        ),
        itemCount: c.folders.length,
        itemBuilder: (context, index) {
          final folder = c.folders[index];
          return _FolderCard(folder: folder, onTap: () => c.openFolder(folder));
        },
      );
    });
  }
}

/// 单个收藏夹卡片（宫格布局）
class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.folder, required this.onTap});
  final FavoriteFolder folder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 封面区域
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                color: AppColors.primary.withValues(alpha: 0.1),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (folder.cover.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                        ),
                        child: const Center(
                          child: Icon(Icons.folder_rounded, color: Colors.white70, size: 40),
                        ),
                      )
                    else
                      Image.network(folder.cover, fit: BoxFit.cover),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.35),
                          ],
                        ),
                      ),
                    ),
                    // 底部右下角图标
                    const Positioned(
                      right: 8,
                      bottom: 8,
                      child: Icon(
                        Icons.folder_open,
                        color: Colors.white70,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 文件夹名
          Text(
            folder.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.black87,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// 点赞 Tab：两列视频宫格
class LikesTab extends GetView<ProfileController> {
  const LikesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      if (c.loadingLikes.value && c.likedItems.isEmpty) {
        return const Center(child: CircularProgressIndicator(color: AppColors.primary));
      }
      return VideoGrid(
        items: c.likedItems,
        onTap: (_) => c.openLikes(),
      );
    });
  }
}