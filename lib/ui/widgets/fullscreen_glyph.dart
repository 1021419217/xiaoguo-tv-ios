import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// 标准全屏切换图标：直接使用 Flutter 自带的
/// Icons.fullscreen / Icons.fullscreen_exit，切换时轻量淡入缩放。
class FullscreenGlyph extends StatelessWidget {
  const FullscreenGlyph({
    super.key,
    required this.expanded,
    this.color = Colors.white,
    this.size = 24,
  });

  /// true = 全屏态（显示退出全屏图标）。
  final bool expanded;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      expanded ? Icons.fullscreen_exit : Icons.fullscreen,
      key: ValueKey<bool>(expanded),
      size: size,
      color: color,
    );
    if (Motion.reduced(context)) return icon;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .9, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: icon,
    );
  }
}
