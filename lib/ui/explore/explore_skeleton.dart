import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme/motion.dart';

/// DawnUI «Skeleton Load» 首页骨架屏：
/// 与探索页同构的占位——hero 大卡、分组标题、海报网格，
/// 一道斜向高光（白 11%）每 1.2s 从左扫到右（DawnUI shimmer 参数：
/// 100° 渐变，透明 35% → 亮 50% → 透明 65%）。
class ExploreSkeleton extends StatefulWidget {
  const ExploreSkeleton({super.key});

  @override
  State<ExploreSkeleton> createState() => _ExploreSkeletonState();
}

class _ExploreSkeletonState extends State<ExploreSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  bool _primed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_primed) return;
    _primed = true;
    // 减弱动效：骨架是静态占位块，不扫高光。
    if (!Motion.reduced(context)) _c.repeat();
  }

  @override
  void dispose() {
    // shimmer 扫描可能仍在 repeat：先停再释放。
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final block = colors.surfaceContainerHigh;
    final form = AppScope.formFactorOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final (cols, gap, inset, heroH) = switch (form) {
      FormFactor.phone => (3, 10.0, 22.0, 196.0),
      FormFactor.window => (
        math.max(2, ((width + 18) / 178).floor()),
        18.0,
        24.0,
        208.0,
      ),
      FormFactor.pad => ((width / 180).floor().clamp(3, 9), 18.0, 22.0, 208.0),
      FormFactor.television => (
        ((width + 20) / 120).floor().clamp(3, 8),
        20.0,
        24.0,
        208.0,
      ),
    };

    Widget blockBox({double? height, double radius = 8, double? w}) =>
        Container(
          width: w,
          height: height,
          decoration: BoxDecoration(
            color: block,
            borderRadius: BorderRadius.circular(radius),
          ),
        );

    Widget cell() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: Container(
            decoration: BoxDecoration(
              color: block,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: .8,
          child: blockBox(height: 12, radius: 6),
        ),
        const SizedBox(height: 6),
        FractionallySizedBox(
          widthFactor: .5,
          child: blockBox(height: 10, radius: 5),
        ),
      ],
    );

    final content = ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        // Hero 大卡占位
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: blockBox(height: heroH, radius: 22),
        ),
        const SizedBox(height: 24),
        // 分组标题条
        Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Row(
            children: [
              blockBox(height: 16, w: 96, radius: 8),
              const Spacer(),
              blockBox(height: 12, w: 48, radius: 6),
            ],
          ),
        ),
        // 海报网格（两行）
        for (var row = 0; row < 2; row++)
          Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              row == 0 ? 16 : gap + 8,
              inset,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) SizedBox(width: gap),
                  Expanded(child: cell()),
                ],
              ],
            ),
          ),
      ],
    );

    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (rect) {
        final t = _c.value;
        // 高光带从左扫到右（超出边界起止，避免边缘突然出现）。
        final shift = -1.2 + 2.4 * t;
        // 浅色下白 11% 高光几乎看不见，浅色主题提到 40%。
        final highlight =
            Theme.of(context).brightness == Brightness.dark
            ? const Color(0x1CFFFFFF)
            : const Color(0x66FFFFFF);
        return LinearGradient(
          begin: Alignment(shift - .5, 0),
          end: Alignment(shift + .5, 0),
          colors: [
            highlight.withValues(alpha: 0),
            highlight,
            highlight.withValues(alpha: 0),
          ],
          stops: const [0.35, 0.5, 0.65],
        ).createShader(rect);
      },
      child: content,
    );
  }
}
