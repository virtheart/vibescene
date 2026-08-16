import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import '../modules/root/root_controller.dart';

/// 自定义标题栏：`TitleBarStyle.hidden` 隐藏了系统标题栏后，
/// 窗口控制（关闭 / 最小化 / 最大化）与置顶功能在此自绘实现。
///
/// 布局：
/// - 左侧：macOS 风格红黄绿圆点按钮（hover 显示符号）
/// - 中间：可拖拽区域（移动窗口，双击最大化）
/// - 右侧：窗口置顶按钮
class CustomTitleBar extends StatefulWidget {
  const CustomTitleBar({super.key, this.onControlTap});

  /// 点击任意窗口控制按钮时回调（用于保持 UI 显示并重置自动隐藏计时）
  final VoidCallback? onControlTap;

  @override
  State<CustomTitleBar> createState() => _CustomTitleBarState();
}

class _CustomTitleBarState extends State<CustomTitleBar> with WindowListener {
  bool _isMaximized = false;
  bool _isAlwaysOnTop = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _loadWindowState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  /// 读取窗口当前状态（最大化 / 置顶），用于初始化按钮显示
  Future<void> _loadWindowState() async {
    try {
      final isMaximized = await windowManager.isMaximized();
      final isAlwaysOnTop = await windowManager.isAlwaysOnTop();
      if (!mounted) return;
      setState(() {
        _isMaximized = isMaximized;
        _isAlwaysOnTop = isAlwaysOnTop;
      });
    } catch (_) {
      // 测试环境（无原生窗口宿主）下忽略
    }
  }

  // ---- 窗口事件：外部变化（快捷键、双击拖拽区等）也同步按钮状态 ----

  @override
  void onWindowMaximize() => setState(() => _isMaximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _isMaximized = false);

  // ---- 窗口控制动作 ----

  void _toggleMaximize() {
    if (_isMaximized) {
      windowManager.unmaximize();
    } else {
      windowManager.maximize();
    }
  }

  Future<void> _toggleAlwaysOnTop() async {
    final target = !_isAlwaysOnTop;
    try {
      await windowManager.setAlwaysOnTop(target);
      if (mounted) setState(() => _isAlwaysOnTop = target);
    } catch (_) {
      // 测试环境（无原生窗口宿主）下忽略
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // 高度 48：给窗口顶部圆角（32px）留出空间，内容不贴圆角弧线
      height: 48,
      child: Row(
        children: [
          // 左侧留白：避开窗口圆角
          const SizedBox(width: 24),
          // 关闭（红）
          _TrafficLightButton(
            color: const Color(0xFFFF5F57),
            icon: Icons.close,
            tooltip: '关闭',
            onTap: () {
              widget.onControlTap?.call();
              windowManager.close();
            },
          ),
          // 最小化（黄）
          _TrafficLightButton(
            color: const Color(0xFFFEBC2E),
            icon: Icons.remove,
            tooltip: '最小化',
            onTap: () {
              widget.onControlTap?.call();
              windowManager.minimize();
            },
          ),
          // 最大化 / 还原（绿）
          _TrafficLightButton(
            color: const Color(0xFF28C840),
            icon: _isMaximized ? Icons.filter_none : Icons.add,
            tooltip: _isMaximized ? '还原' : '最大化',
            onTap: () {
              widget.onControlTap?.call();
              _toggleMaximize();
            },
          ),
          // 中间：空白拖拽移动区域（双击最大化）
          Expanded(
            child: DragToMoveArea(
              child: const SizedBox.expand(),
            ),
          ),
          // 右侧：窗口置顶（18×18，其余三个窗口按钮 15×15）。
          // 图标颜色按页面背景自适应（对比度自适应）：
          // 深色背景（Home/Theater 视频页）→ 白色；浅色背景（Profile）→ 深灰；
          // 置顶激活时 → 品牌蓝。
          Obx(() {
            final bool darkBackground =
                Get.find<RootController>().currentIndex.value != 2;
            final Color iconColor = _isAlwaysOnTop
                ? Colors.blue
                : (darkBackground ? Colors.white : Colors.grey.shade700);
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Tooltip(
                message: _isAlwaysOnTop ? '取消置顶' : '窗口置顶',
                child: GestureDetector(
                  onTap: () {
                    widget.onControlTap?.call();
                    _toggleAlwaysOnTop();
                  },
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: SvgPicture.asset(
                      'assets/svg/pin.svg',
                      width: 12,
                      height: 12,
                      colorFilter:
                          ColorFilter.mode(iconColor, BlendMode.srcIn),
                    ),
                  ),
                ),
              ),
            );
          }),
          // 右侧留白：避开窗口圆角
          const SizedBox(width: 24),
        ],
      ),
    );
  }
}

/// macOS 风格红黄绿圆点按钮：hover 时显示操作符号。
/// 尺寸与右侧置顶按钮统一（15×15）。
class _TrafficLightButton extends StatefulWidget {
  const _TrafficLightButton({
    required this.color,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_TrafficLightButton> createState() => _TrafficLightButtonState();
}

class _TrafficLightButtonState extends State<_TrafficLightButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 15,
            height: 15,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
            child: _hovered
                ? Icon(widget.icon, size: 9, color: Colors.black54)
                : null,
          ),
        ),
      ),
    );
  }
}
