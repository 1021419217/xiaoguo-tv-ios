import 'dart:ui';

import 'package:flutter/material.dart';

import '../../models.dart';
import '../theme/hero_ambience.dart';
import '../theme/motion.dart';
import 'cover_image.dart';

/// 页面背景：跟随首页 Hero 当前海报的全屏氛围渲染（plezy `HeroCarouselBackdrop` 思路）。
///
/// 直接用当前海报大幅模糊铺满整屏，随轮播交叉淡入，顶部保留海报色调、
/// 向下渐隐到石墨深色；无海报或浅色/纯黑主题时退回石墨渐变。
/// 作为全局底层常驻，所有页面共享同一张氛围背景。
class DshBackdrop extends StatelessWidget {
  const DshBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pure = scheme.brightness != Brightness.dark ||
        scheme.surface == Colors.black;
    return RepaintBoundary(
      child: ValueListenableBuilder<Drama?>(
        valueListenable: HeroAmbience.current,
        builder: (context, drama, _) {
          if (pure || drama == null || drama.cover.isEmpty) {
            return CustomPaint(
              painter: _DshBackdropPainter(
                light: scheme.brightness == Brightness.light,
                pureBlack: scheme.surface == Colors.black,
              ),
            );
          }
          return AnimatedSwitcher(
            duration: Motion.reduced(context)
                ? Duration.zero
                : const Duration(milliseconds: 800),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeOut,
            child: KeyedSubtree(
              key: ValueKey('ambient-${drama.id}-${drama.cover}'),
              child: _AmbientLayer(drama: drama),
            ),
          );
        },
      ),
    );
  }
}

class _AmbientLayer extends StatelessWidget {
  const _AmbientLayer({required this.drama});

  final Drama drama;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: 0.68,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 72, sigmaY: 72),
            child: ColorFiltered(
              colorFilter: const ColorFilter.matrix([
                1.20, -0.10, -0.10, 0, 0,
                -0.10, 1.20, -0.10, 0, 0,
                -0.10, -0.10, 1.20, 0, 0,
                0, 0, 0, 1, 0,
              ]),
              child: Transform.scale(
                scale: 1.30,
                child: DramaCover(
                  drama: drama,
                  radius: 0,
                  details: false,
                  crop: true,
                  decodeWidth: 160,
                ),
              ),
            ),
          ),
        ),
        // 顶部轻压暗保证状态栏/顶栏文字可读，向下沉到石墨底保证网格区对比。
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x1A000000),
                Color(0x661C1C1E),
                Color(0xC41C1C1E),
              ],
              stops: [0.0, 0.45, 0.92],
            ),
          ),
        ),
      ],
    );
  }
}

class _DshBackdropPainter extends CustomPainter {
  const _DshBackdropPainter({
    required this.light,
    required this.pureBlack,
  });

  final bool light;
  final bool pureBlack;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: light
              ? const [Color(0xFFF5F5F7), Color(0xFFECECEF)]
              : pureBlack
                  ? const [Colors.black, Colors.black]
                  : const [Color(0xFF212224), Color(0xFF1C1C1E)],
        ).createShader(rect),
    );
    if (pureBlack) return;
    final longest = size.longestSide;
    if (light) {
      _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62,
          const Color(0x181F2022));
      _glow(canvas, Offset(0, size.height), longest * 0.55,
          const Color(0x122A2B2E));
    } else {
      _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62,
          const Color(0x47616368));
      _glow(canvas, Offset(0, size.height), longest * 0.55,
          const Color(0x3D4A4D52));
    }
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: const [0, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(covariant _DshBackdropPainter old) =>
      old.light != light || old.pureBlack != pureBlack;
}
