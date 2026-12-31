import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI «Elastic Switch» 弹性开关：
/// 滑块由两条边、两根弹簧带动——领边先奔（stiff），后沿慢跟（soft spring），
/// 所以移动中先被拉长越过轨道、再在另一端收拢；
/// 按下时滑块先向目标侧「张开」（spread under your finger toward the side it will go）。
class ElasticSwitch extends StatefulWidget {
  const ElasticSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 52,
    this.height = 32,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double width;
  final double height;

  @override
  State<ElasticSwitch> createState() => _ElasticSwitchState();
}

class _ElasticSwitchState extends State<ElasticSwitch>
    with SingleTickerProviderStateMixin {
  // DawnUI 双弹簧：领边 stiff（快曲线），拖尾 soft（弹簧、稍晚出发）。
  static const _lead = Cubic(0.3, 1.4, 0.5, 1);
  static const _trail = Cubic(0.34, 1.56, 0.64, 1);
  static const _totalMs = 560.0;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  static const _pad = 4.0;
  double get _thumb => widget.height - _pad * 2;

  double _fl = 0, _fr = 0, _tl = 0, _tr = 0;
  double _l = 0, _r = 0;
  int _dir = 1;
  bool _primed = false;
  bool _pressed = false;

  double _edge(bool value) =>
      value ? widget.width - _pad - _thumb : _pad;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_primed) {
      _primed = true;
      final x = _edge(widget.value);
      _l = x;
      _r = x + _thumb;
      _fl = _l;
      _fr = _r;
      _tl = _l;
      _tr = _r;
    }
  }

  @override
  void didUpdateWidget(ElasticSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final x = _edge(widget.value);
      // 减弱动效：不做双弹簧拉伸，滑块直接落位。
      if (Motion.reduced(context)) {
        _l = _fl = _tl = x;
        _r = _fr = _tr = x + _thumb;
        _c.stop();
        return;
      }
      _fl = _l;
      _fr = _r;
      _tl = x;
      _tr = x + _thumb;
      _dir = _tl >= _fl ? 1 : -1;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  void _tick() {
    final t = _c.value;
    // 领边：0-260ms 快曲线到位；拖尾：60ms 后出发、走 460ms 弹簧跟上。
    final lt = _lead.transform(((t * _totalMs) / 260).clamp(0.0, 1.0));
    final tt = _trail.transform(
      (((t * _totalMs) - 60) / 460).clamp(0.0, 1.0),
    );
    if (_dir > 0) {
      _r = _fr + (_tr - _fr) * lt;
      _l = _fl + (_tl - _fl) * tt;
    } else {
      _l = _fl + (_tl - _fl) * lt;
      _r = _fr + (_tr - _fr) * tt;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final on = widget.value;
    final enabled = widget.onChanged != null;

    // 按下时滑块向「它要去的那一侧」张开：关→向右侧伸；开→向左侧伸。
    final spreadL = _pressed && on ? 3.0 : 0.0;
    final spreadR = _pressed && !on ? 3.0 : 0.0;

    final track = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: on
            ? colors.primary
            : colors.onSurface.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(widget.height / 2),
      ),
    );

    final knob = AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        _tick();
        final left = _l - spreadL;
        final width = (_r - _l) + spreadL + spreadR;
        return Positioned(
          left: left,
          top: (widget.height - _thumb) / 2,
          width: width,
          height: _thumb,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: on ? colors.onPrimary : colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(_thumb / 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        );
      },
    );

    return Semantics(
      toggled: on,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                widget.onChanged!(!on);
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : .5,
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Stack(clipBehavior: Clip.none, children: [track, knob]),
          ),
        ),
      ),
    );
  }
}
