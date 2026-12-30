import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'focus_ring.dart';

final ValueNotifier<double> headerScrollProgress = ValueNotifier<double>(0);

/// 首页同款磨砂顶栏：内容从背后透出并被模糊，底部一道极细亮线收边。
///
/// [child] 是顶栏内容（标题、按钮等）；作为 AppBar.flexibleSpace 使用时要
/// 传 [fill] = true，此时只铺一层模糊玻璃，文字与图标由 AppBar 自己绘制。
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({super.key, this.child, this.fill = false});

  final Widget? child;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return ValueListenableBuilder<double>(
      valueListenable: headerScrollProgress,
      builder: (context, progress, _) {
        final sigma = 24.0 + 6.0 * progress;
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors.surface.withValues(alpha: 0.66 + 0.20 * progress),
                    colors.surface.withValues(alpha: 0.34 + 0.28 * progress),
                  ],
                ),
                border: Border(
                  bottom: BorderSide(
                    color: (dark ? Colors.white : Colors.black).withValues(
                      alpha: (dark ? 0.07 : 0.08) + 0.06 * progress,
                    ),
                  ),
                ),
              ),
              child: fill ? const SizedBox.expand() : child,
            ),
          ),
        );
      },
    );
  }
}

/// 玻璃标题胶囊：与首页「站源 / 搜索」胶囊同一套低对比磨砂语言，
/// 只加一层均匀玻璃 + 一圈极细描边，不加渐变高光、外发光。
/// 外层 Row + Spacer 保证在 AppBar / Expanded 的紧约束下仍按文字宽度收缩。
class GlassTitle extends StatelessWidget {
  const GlassTitle({
    super.key,
    required this.title,
    this.count,
    this.expand = true,
  });

  final String title;
  final String? count;

  /// 兼容保留参数：true 时占满可用宽度（文字靠左），false 时按文字内容宽度收缩。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Flexible(child: label),
        if (count case final value?) ...[
          const SizedBox(width: 6),
          Text(
            '· $value',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// 玻璃筛选胶囊：替代原来实心的 ChoiceChip / Material 色块，
/// 选中时用主题色低透明度玻璃，未选中用中性磨砂玻璃。
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
    this.height = 42,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : colors.onSurface;
    final primary = colors.primary;
    return FocusRing(
      radius: 999,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: selected
                      ? primary.withValues(alpha: dark ? 0.24 : 0.18)
                      : ink.withValues(alpha: 0.10),
                  border: Border.all(
                    color: selected
                        ? primary.withValues(alpha: 0.42)
                        : ink.withValues(alpha: 0.16),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? primary : ink,
                      ),
                    ),
                    if (badge case final value?)
                      Text(
                        value,
                        style: TextStyle(
                          fontSize: 12,
                          color: (selected ? primary : ink).withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
