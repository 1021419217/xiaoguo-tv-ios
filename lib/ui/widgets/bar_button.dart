import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'dsh_glass.dart';
import 'focus_ring.dart';

/// 顶栏 44 圆形 chrome 按钮：内部直接调用从 dsh-Go 原样移植的 [GlassSurface]
/// （tier: chrome, circle: true），不再自绘底色/渐变/阴影/模糊。
/// 尺寸固定 44×44、图标 22；图标库保持小果现有 Material 图标。
class BarButton extends StatelessWidget {
  const BarButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.accent = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// 保留参数兼容；原版 GlassSurface 主操作强调由调用方传入 style 时体现，
  /// 顶栏返回/刷新为普通 chrome，不再自造灰度差异。
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inactive = onPressed == null;
    if (AppScope.of(context).television) {
      // 电视端保持实心底，遥控器焦点更清晰，也省掉模糊开销。
      return FocusRing(
        radius: 999,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 22),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(44),
            minimumSize: const Size.square(44),
            padding: EdgeInsets.zero,
            backgroundColor: colors.surfaceContainerHigh,
            foregroundColor: Colors.white,
            shape: const CircleBorder(),
          ),
        ),
      );
    }

    return FocusRing(
      radius: 999,
      child: Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: SizedBox(
            width: 44,
            height: 44,
            child: GlassSurface(
              tier: GlassTier.chrome,
              circle: true,
              onTap: onPressed,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: Icon(
                    icon,
                    size: 22,
                    color: colors.onSurface.withValues(
                      alpha: inactive ? 0.38 : 0.92,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
