import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'focus_ring.dart';

/// 首页同款磨砂顶栏：内容从背后透出并被模糊，底部一道极细亮线收边。
///
/// [child] 是顶栏内容（标题、按钮等）；作为 AppBar.flexibleSpace 使用时要
/// 传 [fill] = true，此时只铺一层模糊玻璃，文字与图标由 AppBar 自己绘制。
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({
    super.key,
    this.child,
    this.fill = false,
    this.collapsed = false,
  });

  final Widget? child;
  final bool fill;

  /// 首页下滑收起「站源 / 搜索」行后，顶栏只剩分类条。
  /// 此时滚动内容直接从分类条背后经过，若仍用展开态的极轻渐隐，
  /// 分类文字会与亮海报叠在一起、看起来像「文字突然透明」。
  /// 收缩态把底色平滑提到高不透明，保证分类文字始终清晰可读。
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 底层 DshBackdrop 已经整屏模糊；这里不再叠一层只覆盖 AppBar 高度的
    // BackdropFilter——那层局部二次模糊会在顶栏底边留下一道明显的水平分界
    // （直播页标题与分类之间那条横线）。
    final topAlpha = collapsed ? 1.0 : 0.28;
    final bottomAlpha = collapsed ? 0.92 : 0.0;
    final reduced = Motion.reduced(context);
    return AnimatedContainer(
      duration: reduced ? Duration.zero : Motion.of(context, Motion.medium),
      curve: Motion.standard,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.surface.withValues(alpha: topAlpha),
            colors.surface.withValues(alpha: bottomAlpha),
          ],
        ),
      ),
      child: fill ? const SizedBox.expand() : child,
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
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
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
