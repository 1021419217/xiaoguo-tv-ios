import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI «Star Spark» 星标闪耀：
/// 空心星旋转着退出（rotate 72°, scale .9 → 透明），
/// 实心星带过冲旋转到位（scale 0 → 1、rotate -72° → 0，
/// .55s cubic-bezier(.3,1.7,.5,1)），同时 8 根小射线从星心向外迸出、渐隐。
class SparkStar extends StatefulWidget {
  const SparkStar({
    super.key,
    this.size = 14,
    this.color,
    this.animate = true,
  });

  final double size;
  final Color? color;

  /// 进入时自动播一次（详情页评分展示）；false 时直接是静态实心星。
  final bool animate;

  @override
  State<SparkStar> createState() => _SparkStarState();
}

class _SparkStarState extends State<SparkStar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  Timer? _delay;

  // DawnUI：实心星 .55s cubic-bezier(.3,1.7,.5,1)。
  static const _pop = Cubic(0.3, 1.7, 0.5, 1);

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      // 先让空心星出现一瞬，再闪一下。
      _delay = Timer(const Duration(milliseconds: 240), () {
        if (mounted) _c.forward(from: 0);
      });
    } else {
      _c.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 减弱动效：不闪、不旋转，直接呈现静态实心星。
    if (Motion.reduced(context) && _c.value < 1) {
      _delay?.cancel();
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final st = _pop.transform(((t * 700) / 550).clamp(0.0, 1.0));
          final sp = ((t * 700 - 150) / 480).clamp(0.0, 1.0);
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (sp > 0 && sp < 1)
                CustomPaint(
                  size: Size.square(widget.size),
                  painter: _SparkPainter(
                    progress: sp,
                    color: color,
                    size: widget.size,
                  ),
                ),
              // 空心星：旋转 72° 缩小退出。
              Opacity(
                opacity: (1 - st).clamp(0.0, 1.0),
                child: Transform.rotate(
                  angle: 72 * st * math.pi / 180,
                  child: Transform.scale(
                    scale: 1 - .1 * st,
                    child: Icon(
                      Icons.star_border_rounded,
                      size: widget.size,
                      color: color,
                    ),
                  ),
                ),
              ),
              // 实心星：从 -72° 旋转到位，scale 0 → 1（带过冲）。
              Transform.rotate(
                angle: -72 * (1 - st.clamp(0.0, 1.0)) * math.pi / 180,
                child: Transform.scale(
                  scale: st.clamp(0.0, 1.6),
                  child: Icon(
                    Icons.star_rounded,
                    size: widget.size,
                    color: color,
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

class _SparkPainter extends CustomPainter {
  _SparkPainter({
    required this.progress,
    required this.color,
    required this.size,
  });

  final double progress;
  final Color color;
  final double size;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final center = canvasSize.center(Offset.zero);
    final opacity = math.sin(progress * math.pi).clamp(0.0, 1.0);
    if (opacity <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: opacity * .9)
      ..strokeWidth = (size * .09).clamp(1.1, 2.4)
      ..strokeCap = StrokeCap.round;
    // 8 根射线向外迸出：半径随进度外移，两端点一起走。
    final r0 = size * (.55 + .28 * progress);
    final r1 = r0 + size * .34;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + dir * r0, center + dir * r1, paint);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.progress != progress || old.color != color || old.size != size;
}
