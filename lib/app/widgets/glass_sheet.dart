import 'dart:ui';

import 'package:flutter/material.dart';

/// 玻璃底部弹层（与设置抽屉同视觉）：高斯模糊透明玻璃面板，
/// 左右与底部边距一致、圆角、无灰黑遮罩；窗口变大时限宽居中不拉伸。
///
/// 通过 [showGlassBottomSheet] 以 modal bottom sheet 形式弹出。
class GlassSheet extends StatelessWidget {
  const GlassSheet({
    super.key,
    required this.child,
    this.maxHeightFactor = 0.72,
  });

  final Widget child;

  /// 面板最大高度占屏高比例（内容超出滚动由调用方处理）
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Padding(
      // 左右与底部边距：与设置抽屉一致（缩小一半）
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      // 贴底对齐（modal bottom sheet 全屏约束下 Center 会把面板顶到中间）
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          // 响应式：大窗口限宽 520，避免面板横向拉伸过宽
          constraints: const BoxConstraints(maxWidth: 520),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                constraints:
                    BoxConstraints(maxHeight: size.height * maxHeightFactor),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 0.5,
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹出玻璃底部弹层（透明背景、透明遮罩，点击外部关闭）。
/// 泛型 [T] 返回弹层结果：内部通过 `Navigator.pop(ctx, value)` 返回。
Future<T?> showGlassBottomSheet<T>(
  BuildContext context, {
  required Widget child,
  double maxHeightFactor = 0.72,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: true,
    builder: (_) => GlassSheet(
      maxHeightFactor: maxHeightFactor,
      child: child,
    ),
  );
}
