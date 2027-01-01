import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../local_store.dart';
import '../../models.dart';
import '../app_scope.dart';
import '../theme/hero_ambience.dart';
import '../theme/motion.dart';
import 'cover_image.dart';

/// 全局背景：默认暮紫灰渐变；开启 [LocalStore.ambientBackdrop] 时，
/// 柔和跟随首页 Hero 当前海报做全屏朦胧氛围（plezy `HeroCarouselBackdrop` 思路）。
///
/// 放在 MaterialApp.builder 最底层，所有页面共享同一张底色；
/// 海报色以低透明度「染」在默认底色上，保留朦胧感而不抢内容。
class DshBackdrop extends StatelessWidget {
  const DshBackdrop({super.key, this.store});

  final LocalStore? store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final darkBase = scheme.surface == Colors.black;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([HeroAmbience.current, ?store]),
        builder: (context, _) {
          final drama = HeroAmbience.current.value;
          final enable = store?.ambientBackdrop ?? true;
          // 海报色跟随不只作用于首页：把柔和色调同步给全局主题，
          // 二级页 Scaffold（不透明底色）、顶栏、底栏都会轻微跟随。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            if (!enable || light || darkBase || drama == null) {
              HeroAmbience.clearTint();
            } else if (!HeroAmbience.hasTintFor(drama.id)) {
              unawaited(
                HeroAmbience.updateTint(
                  AppScope.of(context).repository,
                  drama,
                ),
              );
            }
          });
          if (!enable ||
              light ||
              darkBase ||
              drama == null ||
              drama.cover.isEmpty) {
            return CustomPaint(
              painter: _DshBackdropPainter(light: light, pureBlack: darkBase),
            );
          }
          return AnimatedSwitcher(
            duration: Motion.reduced(context)
                ? Duration.zero
                : const Duration(milliseconds: 420),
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
        // 先铺默认底色，让海报色「染」在底色上而不是硬盖，保留朦胧层次。
        const Positioned.fill(
          child: CustomPaint(
            painter: _DshBackdropPainter(light: false, pureBlack: false),
          ),
        ),
        // RepaintBoundary 把模糊结果缓存成独立 layer：AnimatedSwitcher 的
        // 交叉淡入只改 opacity，不会每帧重算全屏高斯模糊；分类横滑时相邻页
        // 海报切换也不再掉帧/闪烁。低分辨率封面放大后本身足够朦胧，
        // sigma 36 就能达到原来 110 的观感，移动端开销降一个量级。
        Opacity(
          opacity: 0.62,
          child: RepaintBoundary(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
              child: Transform.scale(
                scale: 1.40,
                child: DramaCover(
                  drama: drama,
                  radius: 0,
                  details: false,
                  crop: true,
                  decodeWidth: 96,
                ),
              ),
            ),
          ),
        ),
        // 顶部轻压暗保证顶栏文字可读，向下沉到暮紫灰底保证网格区对比。
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x14000000),
                Color(0x5517141B),
                Color(0x9917141B),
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
              ? const [Color(0xFFF6F4F8), Color(0xFFEDEAF1)]
              : pureBlack
                  ? const [Colors.black, Colors.black]
                  : const [
                      Color(0xFF1D1B1F),
                      Color(0xFF141318),
                      Color(0xFF1A171C),
                    ],
          stops: light || pureBlack ? null : const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
    if (pureBlack) return;
    final longest = size.longestSide;
    if (light) {
      _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62,
          const Color(0x182A2433));
      _glow(canvas, Offset(0, size.height), longest * 0.55,
          const Color(0x122A2433));
    } else {
      // 右上角柔和暖棕光晕 + 左下极淡紫灰，对齐实机截图里的底色观感。
      _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62,
          const Color(0x4A3B3230));
      _glow(canvas, Offset(0, size.height), longest * 0.55,
          const Color(0x2630293D));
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
