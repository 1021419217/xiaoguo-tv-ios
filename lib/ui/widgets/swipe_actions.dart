import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// 一个滑动动作。
class SwipeActionItem {
  const SwipeActionItem({
    required this.label,
    required this.color,
    required this.onTap,
    this.foreground,
    this.icon,
  });

  final String label;
  final Color color;
  final Color? foreground;
  final IconData? icon;
  final VoidCallback onTap;
}

/// DawnUI «Swipe Actions» 滑动操作：
/// 向左滑动一行，操作按钮从后面依次长出（拉多少长多少）；
/// 继续拉，最后一个按钮（删除）伸展铺满空隙，松手这一行就被删掉。
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.child,
    required this.actions,
    this.actionWidth = 72,
    this.stretch = 120,
    this.enabled = true,
  });

  final Widget child;
  final List<SwipeActionItem> actions;
  final double actionWidth;

  /// 拉满后最后一个按钮可伸展的额外宽度（铺满空隙）。
  final double stretch;
  final bool enabled;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  double _d = 0;
  bool _reduced = false;
  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  double _from = 0;
  double _to = 0;

  double get _total => widget.actionWidth * widget.actions.length;
  double get _max => _total + widget.stretch;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
  }

  @override
  void initState() {
    super.initState();
    _snap.addListener(() {
      final t = Curves.easeOutCubic.transform(_snap.value);
      setState(() => _d = _from + (_to - _from) * t);
    });
  }

  @override
  void dispose() {
    _snap.stop();
    _snap.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    if ((target - _d).abs() < .5) return;
    // 减弱动效：回弹不播动画，直接落位。
    if (_reduced) {
      _snap.stop();
      setState(() => _d = target);
      return;
    }
    _from = _d;
    _to = target;
    _snap.forward(from: 0);
  }

  void _onUpdate(DragUpdateDetails e) {
    if (!widget.enabled) return;
    _snap.stop();
    setState(() => _d = (_d - e.delta.dx).clamp(0.0, _max));
  }

  void _onEnd(DragEndDetails e) {
    if (!widget.enabled) return;
    final velocity = e.velocity.pixelsPerSecond.dx;
    // 拉满（最后一个按钮已伸展过半）松手 → 删除。
    if (_d >= _total + widget.stretch * .8 ||
        (_d > _total && velocity < -600)) {
      final delete = widget.actions.last;
      setState(() => _d = 0);
      delete.onTap();
      return;
    }
    // 轻甩也能展开/收起。
    if (velocity < -500 || _d >= _total * .45) {
      _animateTo(_total);
    } else {
      _animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.actionWidth;
    final actions = widget.actions;
    // 按钮宽度按 d 分配：依次长出（第 i 个 = clamp(d - i*w, 0, w)），
    // 超过总宽的部分给最后一个按钮伸展。
    final widths = [
      for (var i = 0; i < actions.length; i++)
        (_d - i * w).clamp(0.0, w),
    ];
    if (widths.isNotEmpty) {
      widths[widths.length - 1] += (_d - _total).clamp(0.0, widget.stretch);
    }

    return Stack(
      children: [
        if (_d > 0)
          Positioned.fill(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (var i = 0; i < actions.length; i++)
                  SizedBox(
                    width: widths[i],
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: w,
                        maxWidth: w,
                        child: _actionButton(actions[i]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Transform.translate(
          offset: Offset(-_d, 0),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: _onUpdate,
            onHorizontalDragEnd: _onEnd,
            child: widget.child,
          ),
        ),
      ],
    );
  }

  Widget _actionButton(SwipeActionItem action) {
    final fg = action.foreground ?? Colors.white;
    return Material(
      color: action.color,
      child: InkWell(
        onTap: action.onTap,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (action.icon != null) ...[
                Icon(action.icon, size: 20, color: fg),
                const SizedBox(height: 2),
              ],
              Text(
                action.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
