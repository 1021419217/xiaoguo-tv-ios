import 'package:flutter/material.dart';

import 'dsh_glass.dart';

/// dsh-Go chrome 玻璃按钮容器：直接包装原样移植的 [GlassSurface]
/// （chrome 层：纯色 smoke 72% + σ18 + 饱和度 1.2 + 内沿发丝与顶光 + 外部 even-odd 投影）。
class DshChromeSurface extends StatelessWidget {
  const DshChromeSurface({
    super.key,
    required this.child,
    required this.onTap,
    this.circle = false,
    this.emphasis = false,
    this.radius = 22,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool circle;
  final bool emphasis;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      child: SizedBox(
        height: 44,
        width: circle ? 44 : null,
        child: GlassSurface(
          tier: GlassTier.chrome,
          circle: circle,
          stadium: !circle,
          onTap: onTap,
          child: child,
        ),
      ),
    );
  }
}

/// 44 高 chrome 操作胶囊，用在一二级页顶栏的「管理 / 完成」等入口。
class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.emphasis = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final alpha = onPressed == null ? 0.4 : 0.92;
    return Tooltip(
      message: label,
      child: DshChromeSurface(
        onTap: onPressed,
        emphasis: emphasis,
        semanticLabel: label,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: icon == null ? 18 : 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              if (icon case final icon?)
                Icon(icon, size: 20, color: ink.withValues(alpha: alpha)),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ink.withValues(alpha: alpha),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 44 圆形 chrome 图标钮：与 [GlassPillButton] 共用原版 GlassSurface。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: DshChromeSurface(
        circle: true,
        onTap: onPressed,
        semanticLabel: tooltip,
        child: Icon(
          icon,
          size: 22,
          color: ink.withValues(alpha: onPressed == null ? 0.4 : 0.92),
        ),
      ),
    );
  }
}
