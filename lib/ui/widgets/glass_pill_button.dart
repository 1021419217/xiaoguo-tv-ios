import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// 和首页「搜索」胶囊同一套视觉：毛玻璃模糊 + 对角渐变 + 极细描边，
/// 高 42、圆角 21、14px 粗体字。用在一二级页顶栏的「管理 / 完成」等操作入口。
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

  /// 强调态（如管理态「完成」）：底色更实一点，文字更亮。
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : theme.colorScheme.onSurface;
    final glass = dark ? Colors.white : theme.colorScheme.onSurface;
    final active = onPressed != null;
    final topAlpha = emphasis ? (dark ? 0.20 : 0.12) : (dark ? 0.12 : 0.07);
    final bottomAlpha = emphasis ? (dark ? 0.10 : 0.06) : (dark ? 0.05 : 0.03);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Opacity(
          opacity: active ? 1 : 0.4,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(21),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(21),
              splashColor: glass.withValues(alpha: 0.10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    height: 42,
                    padding: EdgeInsets.fromLTRB(
                      icon == null ? 16 : 13,
                      0,
                      icon == null ? 16 : 14,
                      0,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          glass.withValues(alpha: topAlpha),
                          glass.withValues(alpha: bottomAlpha),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(21),
                      border: Border.all(
                        color: glass.withValues(alpha: dark ? 0.16 : 0.12),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon case final icon?) ...[
                          Icon(
                            icon,
                            size: 18,
                            color: ink.withValues(alpha: 0.92),
                          ),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: ink.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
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
