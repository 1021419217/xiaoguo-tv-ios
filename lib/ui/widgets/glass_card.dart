import 'package:flutter/material.dart';

/// 全局玻璃卡片：深色照抄 dsh-Go `GlassTier.card`（白 5% 填充 + 白 7% 发丝描边，
/// blurSigma = 0）。真正的层次来自 DshBackdrop 的固定渐变与两团光晕；
/// 逐卡高斯模糊会触发大量 saveLayer 合成导致转场重影与掉帧，故不使用。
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
      color: tint ?? const Color(0x0DFFFFFF), // white 5%
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: const BorderSide(color: Color(0x12FFFFFF), width: 0.5), // hairline white 7%
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
