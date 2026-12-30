import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';

import 'focus_ring.dart';

/// 照抄 dsh-Go `featherFade`：用 easeInOutCubic 8 段采样，线性斜坡会读成硬边。
LinearGradient _featherFade(Color color, double height, double solidUntil) {
  const samples = 8;
  final solid = (solidUntil / height).clamp(0.0, 1.0);
  final colors = <Color>[color, color];
  final stops = <double>[0, solid];
  for (var i = 1; i <= samples; i++) {
    final t = i / samples;
    final keep = 1 - Curves.easeInOutCubic.transform(t);
    colors.add(color.withValues(alpha: color.a * keep));
    stops.add(solid + (1 - solid) * t);
  }
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: colors,
    stops: stops,
  );
}

class _FeatherFadePainter extends CustomPainter {
  const _FeatherFadePainter(this.color, this.feather);

  final Color color;
  final double feather;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 0) return;
    final height = size.height;
    final solidUntil = (height - feather).clamp(0.0, height);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = _featherFade(color, height, solidUntil)
            .createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _FeatherFadePainter old) =>
      old.color != color || old.feather != feather;
}

/// dsh-Go 的顶栏羽化罩（TopFade）：顶栏没有整条大玻璃底板、没有底部亮线，
/// 羽化罩实心铺住整个顶栏按钮区，只在底部最后 16dp 羽化淡出。
///
/// 高度契约：
/// - [fill] 为 true（AppBar `flexibleSpace`）：铺满 AppBar 给定的约束高度
///   （状态栏 + 工具栏），按钮区实心、底部 16dp 羽化，不额外加高。
/// - [child] 非空（浮在列表上的顶栏）：自身高度由 [child] 决定，child 正常参与
///   布局绝不溢出，`_headerKey` 量到的即是含状态栏的完整顶栏高度。
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({super.key, this.child, this.fill = false});

  final Widget? child;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surface;
    if (fill) {
      return SizedBox.expand(
        child: CustomPaint(painter: _FeatherFadePainter(color, 16)),
      );
    }
    final child = this.child;
    if (child != null) {
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _FeatherFadePainter(color, 16)),
          ),
          child,
        ],
      );
    }
    final fallback = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    return SizedBox(
      height: fallback,
      width: double.infinity,
      child: CustomPaint(painter: _FeatherFadePainter(color, 16)),
    );
  }
}

/// dsh-Go 的纯文字标题：不套玻璃胶囊、不加模糊、不描边，
/// 靠字重 600 + 灰度分层；顶栏只承担「干净的一行字」，
/// 大字小字的错落交给页面内容顶部的 26/600 标题与 14 灰副标题。
class GlassTitle extends StatelessWidget {
  const GlassTitle({
    super.key,
    required this.title,
    this.count,
    this.expand = true,
  });

  final String title;
  final String? count;

  /// 是否用 Spacer 占满整行。嵌在一行里（标题后面还要放筛选胶囊）时传 false，
  /// 否则内部 Spacer 会把后面的胶囊挤出去。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    return Row(
      children: [
        Semantics(
          header: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    letterSpacing: defaultTargetPlatform == TargetPlatform.iOS ? -0.2 : 0,
                    color: ink,
                  ),
                ),
              ),
              if (count case final value?) ...[
                const SizedBox(width: 6),
                Text(
                  '· $value',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (expand) const Spacer(),
      ],
    );
  }
}

/// dsh-Go 筛选胶囊（CapsuleChoiceChip）：白 7% 底、无描边、零模糊、13px，
/// 选中反色（onSurface 底 + surface 字），不用品牌色高亮。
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
    final fill = selected
        ? colors.onSurface
        : (dark ? Colors.white.withValues(alpha: 0.07) : ink.withValues(alpha: 0.05));
    final foreground = selected ? colors.surface : colors.onSurfaceVariant;
    return FocusRing(
      radius: 999,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: ShapeDecoration(
              color: fill,
              shape: const StadiumBorder(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
                if (badge case final value?)
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: foreground.withValues(alpha: 0.7),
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
