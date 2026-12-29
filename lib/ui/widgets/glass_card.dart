import 'package:flutter/material.dart';

/// 全局玻璃卡片：深色下用「半透明白渐变 + 细高光描边」模拟磨砂玻璃厚度。
/// 不逐卡使用 BackdropFilter：列表里几十张卡片同时做高斯模糊会触发大量
/// saveLayer 合成，造成二级页转场重影与滚动掉帧。底栏等少量静态容器仍保留真模糊。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.radius = 18,
    this.tint,
  });

  final Widget child;
  final double radius;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    if (!dark) {
      return Material(
        color: tint ?? theme.colorScheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    return Material(
      color: tint ?? const Color(0x0DFFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: const BorderSide(color: Color(0x2BFFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0x26FFFFFF), // 15%
              Color(0x12FFFFFF), // 7%
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
