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
class DshBackdrop extends StatefulWidget {
  const DshBackdrop({super.key, this.store});

  final LocalStore? store;

  @override
  State<DshBackdrop> createState() => _DshBackdropState();
}

class _DshBackdropState extends State<DshBackdrop> {
  String? _lastAmbient;
  int _ambientSeq = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final darkBase = scheme.surface == Colors.black;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([HeroAmbience.current, ?widget.store]),
        builder: (context, _) {
          final drama = HeroAmbience.current.value;
          final enable = widget.store?.ambientBackdrop ?? true;
          // 海报色跟随不只作用于首页：把柔和色调同步给全局主题，
          // 二级页 Scaffold（不透明底色）、顶栏、底栏都会轻微跟随。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            // 关掉「首页大海报」后不再有任何 Hero 写氛围，必须主动清空
            // 上一次残留的 current/tint，否则背景和二级页底色会一直卡在
            // 关掉前的那张海报色上，回不到默认暮紫灰底色。
            if (!(widget.store?.showHero ?? true)) {
              HeroAmbience.clear();
              return;
            }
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
          // 默认底色常驻最底层，海报层只在其上柔和淡入淡出。
          // 以前 _AmbientLayer 自己带一层不透明底色，切源/换海报时新旧两层
          // 交叉淡出会短暂压暗成「黑一下闪一下」；底色恒定后不再有黑闪。
          final showAmbient = enable &&
              (widget.store?.showHero ?? true) &&
              !light &&
              !darkBase &&
              drama != null &&
              drama.cover.isNotEmpty;
          if (showAmbient) {
            // 快速来回切换同一张海报时，AnimatedSwitcher 的旧子还没退场、
            // 新子若沿用同一 id+cover key 会触发 Duplicate keys found。
            // 用递增序号做 key，保证同一时刻两个子项 key 必不相同。
            final identity = '${drama.id}-${drama.cover}';
            if (identity != _lastAmbient) {
              _lastAmbient = identity;
              _ambientSeq++;
            }
          } else {
            // 关闭「首页大海报」/ 氛围后清空 identity：再打开同一张海报时
            // 必须递增序号，否则与尚未退场完的旧层撞 key。
            _lastAmbient = null;
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _DshBackdropPainter(
                  light: light,
                  pureBlack: darkBase,
                ),
              ),
              if (showAmbient)
                AnimatedSwitcher(
                  duration: Motion.reduced(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 420),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeOut,
                  child: KeyedSubtree(
                    key: ValueKey('ambient-$_ambientSeq'),
                    child: _AmbientLayer(drama: drama),
                  ),
                ),
              // 顶部轻压暗保证顶栏文字可读，向下沉到暮紫灰底保证网格区对比。
              // 常驻在海报层之上，不随交叉淡入一起淡出，避免切源瞬间变暗；
              // 仅在深色 + 海报氛围开启时绘制，浅色 / 纯黑 / 氛围关闭时不压暗底色。
              if (showAmbient)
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
    // 默认底色与压暗渐变都已常驻在外层 Stack，这里只渲染 62% 柔和海报层，
    // 交叉淡入时不会压暗底色，切源/轮播都不再有「黑一下闪一下」。
    // RepaintBoundary 把模糊结果缓存成独立 layer：AnimatedSwitcher 的
    // 交叉淡入只改 opacity，不会每帧重算全屏高斯模糊；分类横滑时相邻页
    // 海报切换也不再掉帧/闪烁。低分辨率封面放大后本身足够朦胧，
    // sigma 36 就能达到原来 110 的观感，移动端开销降一个量级。
    return Opacity(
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
