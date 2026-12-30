import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'dsh_backdrop.dart';

/// dsh-Go chrome 玻璃的单一出口（参数集中在 [DshChrome]，与 BarButton 一致）：
/// 44 高、烟灰 72% + 白 9% 发丝 + 顶高光白 12% + σ18 + 两层外投影；
/// 按下缩到 0.97（150ms，经 Motion.of）。
class DshChromeSurface extends StatefulWidget {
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
  State<DshChromeSurface> createState() => _DshChromeSurfaceState();
}

class _DshChromeSurfaceState extends State<DshChromeSurface> {
  var _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final active = widget.onTap != null;
    final borderRadius = widget.circle ? null : BorderRadius.circular(widget.radius);
    final shape = widget.circle
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: borderRadius!);
    final border = Border.all(color: DshChrome.hairline(context), width: 0.5);
    final inner = Container(
      decoration: BoxDecoration(
        shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: borderRadius,
        gradient: DshChrome.surfaceGradient(
          context,
          active: active,
          emphasis: widget.emphasis,
        ),
        border: border,
      ),
      child: widget.child,
    );
    return Semantics(
      button: true,
      enabled: active,
      label: widget.semanticLabel,
      child: AnimatedScale(
        scale: _pressed && active ? 0.97 : 1,
        duration: Motion.of(context, Motion.short),
        curve: Motion.standard,
        child: Container(
          height: widget.circle ? DshChrome.size : 44,
          width: widget.circle ? DshChrome.size : null,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: borderRadius,
            boxShadow: DshChrome.shadows(context),
          ),
          child: Material(
            color: Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onTapDown: (_) => _setPressed(true),
              onTapUp: (_) => _setPressed(false),
              onTapCancel: () => _setPressed(false),
              customBorder: shape,
              splashColor: ink.withValues(alpha: 0.10),
              child: widget.circle
                  ? ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: DshChrome.blurSigma,
                          sigmaY: DshChrome.blurSigma,
                        ),
                        child: inner,
                      ),
                    )
                  : ClipRRect(
                      borderRadius: borderRadius!,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: DshChrome.blurSigma,
                          sigmaY: DshChrome.blurSigma,
                        ),
                        child: inner,
                      ),
                    ),
            ),
          ),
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
    return Tooltip(
      message: label,
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: DshChromeSurface(
          onTap: onPressed,
          emphasis: emphasis,
          semanticLabel: label,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: icon == null ? 18 : 15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon case final icon?) ...[
                  Icon(icon, size: 20, color: ink.withValues(alpha: 0.92)),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ink.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 44 圆形 chrome 图标钮：与 [GlassPillButton] / [BarButton] 同一套材质。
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
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: DshChromeSurface(
          circle: true,
          onTap: onPressed,
          semanticLabel: tooltip,
          child: Icon(icon, size: 22, color: ink.withValues(alpha: 0.92)),
        ),
      ),
    );
  }
}
