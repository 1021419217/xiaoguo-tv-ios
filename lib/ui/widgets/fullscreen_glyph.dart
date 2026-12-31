import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI «Fullscreen» 全屏切换图标：
/// 四角括号依次向外推到边缘（每个角延迟 50ms、0.45s 带回弹），
/// 中心方块同时从内嵌放大到铺满（延迟 100ms、0.5s）。
/// 参数移植自 DawnUI：cubic-bezier(.3,1.4,.5,1) / (.3,1.3,.5,1)。
class FullscreenGlyph extends StatefulWidget {
  const FullscreenGlyph({
    super.key,
    required this.expanded,
    this.color = Colors.white,
    this.size = 24,
  });

  /// true = 全屏态（四角推在边缘），false = 收起态（四角聚在中间）。
  final bool expanded;
  final Color color;
  final double size;

  @override
  State<FullscreenGlyph> createState() => _FullscreenGlyphState();
}

class _FullscreenGlyphState extends State<FullscreenGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    _c.value = widget.expanded ? 1 : 0;
  }

  @override
  void didUpdateWidget(FullscreenGlyph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded == widget.expanded) return;
    // 减弱动效：直接切换到目标态，不播推挤过渡。
    if (Motion.reduced(context)) {
      _c.stop();
      _c.value = widget.expanded ? 1 : 0;
    } else {
      widget.expanded ? _c.forward() : _c.reverse();
    }
  }

  @override
  void dispose() {
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => CustomPaint(
      size: Size(widget.size, widget.size * .78),
      painter: _FullscreenPainter(t: _c.value, color: widget.color),
    ),
  );
}

class _FullscreenPainter extends CustomPainter {
  _FullscreenPainter({required this.t, required this.color});

  /// 0 = 收起，1 = 展开。
  final double t;
  final Color color;

  // DawnUI 时间轴：总 650ms。
  // 四角：各延迟 0/50/100/150ms、走 450ms，cubic-bezier(.3,1.4,.5,1)。
  // 中心方块：延迟 100ms、走 500ms，cubic-bezier(.3,1.3,.5,1)。
  static const _cornerCurve = Cubic(0.3, 1.4, 0.5, 1);
  static const _boxCurve = Cubic(0.3, 1.3, 0.5, 1);
  static const _totalMs = 650.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // 设计基准 112x84，等比缩放到目标尺寸。
    final sx = w / 112, sy = h / 84;
    final tMs = t * _totalMs;

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .07
      ..strokeCap = StrokeCap.round;

    // ① 中心方块：inset 32x24 → 展开时 7x7（半透明填充，与 DawnUI 深灰块同理）。
    final tc = _boxCurve.transform(((tMs - 100) / 500).clamp(0.0, 1.0));
    final ix = (32 + (7 - 32) * tc) * sx;
    final iy = (24 + (7 - 24) * tc) * sy;
    final box = RRect.fromRectAndRadius(
      Rect.fromLTRB(ix, iy, w - ix, h - iy),
      Radius.circular(w * .09),
    );
    canvas.drawRRect(
      box,
      Paint()..color = color.withValues(alpha: .34),
    );

    // ② 四角：18x18 框的相邻两边；展开时各向外 translate(±24, ±16)。
    final len = 18 * sx;
    for (var i = 0; i < 4; i++) {
      final p = _cornerCurve.transform(
        ((tMs - i * 50) / 450).clamp(0.0, 1.0),
      );
      // 每个角：框左上角起点 + 展开位移（按 DawnUI：左上(-24,-16)、右上(+24,-16)、
      // 右下(+24,+16)、左下(-24,+16)）。
      final double bx0, by0, dx, dy;
      switch (i) {
        case 0:
          bx0 = 24 * sx;
          by0 = 16 * sy;
          dx = -24 * sx;
          dy = -16 * sy;
        case 1:
          bx0 = w - 24 * sx - len;
          by0 = 16 * sy;
          dx = 24 * sx;
          dy = -16 * sy;
        case 2:
          bx0 = w - 24 * sx - len;
          by0 = h - 16 * sy - len;
          dx = 24 * sx;
          dy = 16 * sy;
        default:
          bx0 = 24 * sx;
          by0 = h - 16 * sy - len;
          dx = -24 * sx;
          dy = 16 * sy;
      }
      final bx = bx0 + dx * p;
      final by = by0 + dy * p;
      final path = Path();
      // 左上角：上边 + 左边；右上角：上边 + 右边；其余镜像。
      final top = i == 0 || i == 1;
      final leftSide = i == 0 || i == 3;
      if (top) {
        path.moveTo(bx, by);
        path.lineTo(bx + len, by);
      } else {
        path.moveTo(bx, by + len);
        path.lineTo(bx + len, by + len);
      }
      if (leftSide) {
        path.moveTo(bx, by);
        path.lineTo(bx, by + len);
      } else {
        path.moveTo(bx + len, by);
        path.lineTo(bx + len, by + len);
      }
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_FullscreenPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.color != color;
}
