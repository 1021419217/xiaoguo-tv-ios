import 'package:flutter/material.dart';

/// 页面背景：照抄 dsh-Go `AppBackdrop._gradient`（石墨深色）。
///
/// - 底层：竖向 LinearGradient(topCenter -> bottomCenter) `#212224 -> #1C1C1E`
/// - 右上：主光晕 `#616368 @28%`，圆心 (0.92w, 0)，半径 0.62 * 最长边
/// - 左下：辅光晕 `#4A4D52 @24%`，圆心 (0, h)，半径 0.55 * 最长边
///
/// 同一主题内所有页共用同一张背景，切 tab 背景不动；页面底色依旧不透明，
/// 所以 push 二级页不会出现透底重影。
class DshBackdrop extends StatelessWidget {
  const DshBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (scheme.brightness != Brightness.dark || scheme.surface == Colors.black) {
      return ColoredBox(color: scheme.surface);
    }
    return RepaintBoundary(
      child: CustomPaint(painter: _DshBackdropPainter(scheme.surface)),
    );
  }
}

class _DshBackdropPainter extends CustomPainter {
  const _DshBackdropPainter(this.fallback);

  final Color fallback;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF212224), Color(0xFF1C1C1E)],
        ).createShader(rect),
    );
    final longest = size.longestSide;
    _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62, const Color(0x47616368));
    _glow(canvas, Offset(0, size.height), longest * 0.55, const Color(0x3D4A4D52));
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
  bool shouldRepaint(covariant _DshBackdropPainter old) => old.fallback != fallback;
}
