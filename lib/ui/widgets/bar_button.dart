import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme/motion.dart';
import 'dsh_backdrop.dart';
import 'focus_ring.dart';

/// 顶栏 44 圆形 chrome 按钮：照搬 dsh-Go `GlassIconButton` +
/// `DshSurfaces.dark(graphite).chrome`，参数统一从 [DshChrome] 取。
/// 按下缩到 0.97（150ms，经 Motion.of 尊重系统「减少动态效果」）。
class BarButton extends StatefulWidget {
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

  /// 主操作强调：底色更实一点，不产生额外图层或发光。
  final bool accent;

  @override
  State<BarButton> createState() => _BarButtonState();
}

class _BarButtonState extends State<BarButton> {
  var _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (AppScope.of(context).television) {
      // 电视端保持实心底，遥控器焦点更清晰，也省掉模糊开销。
      return FocusRing(
        radius: 999,
        child: IconButton(
          tooltip: widget.tooltip,
          onPressed: widget.onPressed,
          icon: Icon(widget.icon, size: 22),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(DshChrome.size),
            minimumSize: const Size.square(DshChrome.size),
            padding: EdgeInsets.zero,
            backgroundColor: colors.surfaceContainerHigh,
            foregroundColor: Colors.white,
            shape: const CircleBorder(),
          ),
        ),
      );
    }

    final inactive = widget.onPressed == null;
    return FocusRing(
      radius: 999,
      child: Tooltip(
        message: widget.tooltip,
        child: Semantics(
          button: true,
          label: widget.tooltip,
          child: AnimatedScale(
            scale: _pressed && !inactive ? 0.97 : 1,
            duration: Motion.of(context, Motion.short),
            curve: Motion.standard,
            child: Container(
              width: DshChrome.size,
              height: DshChrome.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: DshChrome.shadows(context),
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onPressed,
                  onTapDown: (_) => _setPressed(true),
                  onTapUp: (_) => _setPressed(false),
                  onTapCancel: () => _setPressed(false),
                  customBorder: const CircleBorder(),
                  splashColor: colors.onSurface.withValues(alpha: 0.10),
                  child: ClipOval(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: DshChrome.blurSigma,
                        sigmaY: DshChrome.blurSigma,
                      ),
                      child: Container(
                        width: DshChrome.size,
                        height: DshChrome.size,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: DshChrome.surfaceGradient(
                            context,
                            active: !inactive,
                            emphasis: widget.accent,
                          ),
                          border: Border.all(
                            color: DshChrome.hairline(context),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          widget.icon,
                          size: DshChrome.iconSize,
                          color: colors.onSurface
                              .withValues(alpha: inactive ? 0.38 : 0.92),
                        ),
                      ),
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
