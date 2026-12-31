import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/motion.dart';

/// DawnUI · 11 Intuition · Scrub Preview（拖动预览）的 Flutter 移植：
/// 拖动 / 悬停进度条时，一张时间卡片浮在轨道上方跟着目标位置走，但像「绳子上的卡片」
/// 带一点滞后——
///   · x 跟随：弹簧 stiffness 140 / damping 16（略欠阻尼，会轻轻荡一下再停）；
///   · 出现：opacity 0→1、scale 0.9→1、translateY 6→0，弹簧 stiffness 280 / damping 24；
///   · 卡片中心夹在轨道两端之内（同 DawnUI `clamp(x, BX + TW/2, BX + BW - TW/2)`）；
///   · 悬停时轨道上还有一道半透明白色「幽灵」进度（rgba(255,255,255,.3)），
///     标出松手后会跳到哪；真正拖动时拇指本身已经在走，不再叠画。
///
/// 小果没有逐帧缩略图（media_kit 的 `Player.screenshot` 只能拿当前帧，
/// 拿不到拖动目标时刻的画面），所以卡片里只显示目标时刻，
/// 弹簧跟随 / 夹边 / 进出场手感照 DawnUI 原件。
class ScrubPreview extends StatefulWidget {
  const ScrubPreview({
    super.key,
    required this.visible,
    required this.anchorX,
    required this.trackWidth,
    required this.inset,
    required this.barHeight,
    required this.label,
    this.showGhost = false,
  });

  /// 是否显示（拖动中或桌面悬停中）。
  final bool visible;

  /// 目标位置（拇指中心）在轨道内的 x。
  final double anchorX;

  /// 轨道盒宽。
  final double trackWidth;

  /// 轨道左右内缩（SeekBar 里等于拇指半径 + 1）。
  final double inset;

  /// 可见轨道条的高度（不是触摸区高度）。
  final double barHeight;

  /// 目标时刻文本（formatClock）。
  final String label;

  /// 是否画悬停幽灵进度条。
  final bool showGhost;

  @override
  State<ScrubPreview> createState() => _ScrubPreviewState();
}

class _ScrubPreviewState extends State<ScrubPreview>
    with TickerProviderStateMixin {
  // DawnUI 弹簧参数：x 跟随 [140, 16]、出现 [280, 24]。
  static const SpringDescription _follow =
      SpringDescription(mass: 1, stiffness: 140, damping: 16);
  static const SpringDescription _appear =
      SpringDescription(mass: 1, stiffness: 280, damping: 24);

  static const TextStyle _textStyle = TextStyle(
    color: Colors.white,
    fontSize: 13,
    height: 1.0,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const double _hPad = 10; // 卡片左右内边距
  static const double _gap = 8; // 卡片底边离轨道条顶边

  late final AnimationController _x = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _on = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  double _cardWidth(String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width + _hPad * 2;
  }

  /// 卡片中心的目标 x：夹在轨道两端之内，卡片不会探出轨道。
  double _clampedX() {
    final cardW = _cardWidth(widget.label);
    final min = cardW / 2;
    final max = math.max(min, widget.trackWidth - cardW / 2);
    return widget.anchorX.clamp(min, max).toDouble();
  }

  @override
  void didUpdateWidget(covariant ScrubPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 减弱动效：卡片不荡弹簧，位置与显隐直接落位。
    if (Motion.reduced(context)) {
      _x.stop();
      _on.stop();
      if (widget.visible) _x.value = _clampedX();
      _on.value = widget.visible ? 1 : 0;
      return;
    }
    if (widget.visible != oldWidget.visible) {
      if (widget.visible) {
        // 出现时直接落在指针处，不从旧位置滑进来。
        _x.value = _clampedX();
        _on.animateWith(SpringSimulation(_appear, _on.value, 1, _on.velocity));
      } else {
        _x.stop();
        _on.animateWith(SpringSimulation(_appear, _on.value, 0, _on.velocity));
      }
      return;
    }
    if (!widget.visible) return;
    final target = _clampedX();
    if ((target - _x.value).abs() > 0.01 || _x.velocity.abs() > 0.5) {
      _x.animateWith(SpringSimulation(_follow, _x.value, target, _x.velocity));
    }
  }

  @override
  void dispose() {
    _x.stop();
    _on.stop();
    _x.dispose();
    _on.dispose();
    super.dispose();
  }

  Widget _card(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: _hPad, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .78),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white.withValues(alpha: .22)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .45),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Text(label, maxLines: 1, style: _textStyle),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 卡片浮在轨道条上方：底边 = 轨道中心 + 半个条高 + 间距。
        final bottom =
            constraints.maxHeight / 2 + widget.barHeight / 2 + _gap;
        return AnimatedBuilder(
          animation: Listenable.merge([_x, _on]),
          builder: (context, _) {
            final on = _on.value;
            final opacity = on.clamp(0.0, 1.0);
            if (opacity <= 0.001 && !widget.visible) {
              return const SizedBox.shrink();
            }
            return Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.showGhost)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GhostPainter(
                        x: widget.anchorX,
                        inset: widget.inset,
                        barHeight: widget.barHeight,
                        alpha: .30 * opacity,
                      ),
                    ),
                  ),
                Positioned(
                  left: _x.value - _cardWidth(widget.label) / 2,
                  bottom: bottom,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, (1 - on) * 6),
                      child: Transform.scale(
                        scale: .9 + .1 * on,
                        alignment: Alignment.bottomCenter,
                        child: _card(widget.label),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// 悬停幽灵进度：轨道上从起点到目标位置的一道半透明白条。
class _GhostPainter extends CustomPainter {
  const _GhostPainter({
    required this.x,
    required this.inset,
    required this.barHeight,
    required this.alpha,
  });

  final double x;
  final double inset;
  final double barHeight;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0) return;
    final left = inset;
    final right = x.clamp(left, math.max(left, size.width - inset)).toDouble();
    if (right <= left) return;
    final centerY = size.height / 2;
    final rect = Rect.fromLTRB(
      left,
      centerY - barHeight / 2,
      right,
      centerY + barHeight / 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(barHeight / 2)),
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _GhostPainter old) =>
      old.x != x ||
      old.inset != inset ||
      old.barHeight != barHeight ||
      old.alpha != alpha;
}
