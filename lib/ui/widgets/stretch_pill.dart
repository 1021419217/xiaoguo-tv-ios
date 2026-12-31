import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI 蠕虫拉伸（worm stretch）：
/// 胶囊移动时「领边先奔、拖尾后跟」——
/// 前沿用快曲线（0.28s，cubic-bezier(.5,0,.2,1)）先冲过去，
/// 后沿用弹簧（0.5s，延迟 0.08s，cubic-bezier(.34,1.56,.64,1)）慢慢追上来，
/// 于是胶囊被先拉长、再收拢，像虫子在爬。
///
/// 移植自 DawnUI `stretch()`（worm-dots / underline-tabs / elastic-tabs 共用）。
class StretchPill extends StatefulWidget {
  const StretchPill({
    super.key,
    required this.targetLeft,
    required this.targetWidth,
    required this.height,
    required this.color,
    this.radius,
  });

  /// 目标位置（左边缘）与宽度——父级每次变化即触发一次蠕虫过渡。
  final double targetLeft;
  final double targetWidth;
  final double height;
  final Color color;

  /// 默认取 height/2 的全圆角胶囊。
  final double? radius;

  @override
  State<StretchPill> createState() => _StretchPillState();
}

class _StretchPillState extends State<StretchPill>
    with SingleTickerProviderStateMixin {
  // DawnUI 双曲线：领边（快）与拖尾（弹簧）。
  static const _fast = Cubic(0.5, 0, 0.2, 1);
  static const _spring = Cubic(0.34, 1.56, 0.64, 1);

  // 时间轴：总 580ms；领边 0-280ms；拖尾 80-580ms（见 stretch() 参数 .28/.5/.08）。
  static const _leadEnd = 280 / 580;
  static const _trailStart = 80 / 580;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 580),
  );

  // 起点/终点边（快照），以及当前渲染边。
  double _fl = 0, _fr = 0, _tl = 0, _tr = 0;
  double _l = 0, _r = 0;
  int _dir = 1;
  bool _primed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_primed) {
      _primed = true;
      _l = widget.targetLeft;
      _r = widget.targetLeft + widget.targetWidth;
      _fl = _l;
      _fr = _r;
      _tl = _l;
      _tr = _r;
    }
  }

  @override
  void didUpdateWidget(StretchPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nl = widget.targetLeft;
    final nr = widget.targetLeft + widget.targetWidth;
    if ((nl - _tl).abs() < 0.5 && (nr - _tr).abs() < 0.5) return;
    // 减弱动效：不做蠕虫过渡，直接落位。
    if (Motion.reduced(context)) {
      _l = _fl = _tl = nl;
      _r = _fr = _tr = nr;
      _c.stop();
      return;
    }
    // 从「当前渲染值」出发（上一次动画没走完也要接得上，跟手不闪跳）。
    _fl = _l;
    _fr = _r;
    _tl = nl;
    _tr = nr;
    _dir = nl >= _fl ? 1 : -1;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  void _tick() {
    final t = _c.value;
    // 领边（快曲线，区间 0 → _leadEnd）
    final lt = _fast.transform((t / _leadEnd).clamp(0.0, 1.0));
    // 拖尾（弹簧，延迟 _trailStart 后走完）
    final tt = _spring.transform(
      ((t - _trailStart) / (1 - _trailStart)).clamp(0.0, 1.0),
    );
    if (_dir > 0) {
      // 向右：右边是领边，左边是拖尾
      _r = _fr + (_tr - _fr) * lt;
      _l = _fl + (_tl - _fl) * tt;
    } else {
      // 向左：左边是领边，右边是拖尾
      _l = _fl + (_tl - _fl) * lt;
      _r = _fr + (_tr - _fr) * tt;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        _tick();
        final width = (_r - _l).clamp(4.0, double.infinity);
        return Positioned(
          left: _l,
          width: width,
          height: widget.height,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(
                  widget.radius ?? widget.height / 2,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
