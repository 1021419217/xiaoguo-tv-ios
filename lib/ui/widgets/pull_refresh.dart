import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// 自定义下拉刷新（对齐 guoapp 上游 2.0.4+116）：
/// 往回推时先把指示器收起再滚动内容，松手未过触发点则取消刷新。
/// 下拉过程中顶部弹出一个 270° 开口细弧，过阈值松手触发 [onRefresh]。
class PullRefresh extends StatefulWidget {
  const PullRefresh({
    super.key,
    required this.onRefresh,
    this.edgeOffset = 0,
    required this.child,
  });
  final RefreshCallback onRefresh;
  final double edgeOffset;
  final Widget child;

  @override
  State<PullRefresh> createState() => PullRefreshState();
}

class PullRefreshState extends State<PullRefresh>
    with TickerProviderStateMixin {
  static const _size = 28.0;
  static const _displacement = 40.0;
  static const _reach = .25;

  late final _pull = AnimationController(vsync: this, upperBound: 1.5);

  /// 到达阈值时轻轻一弹。
  late final _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  /// 刷新中：开口细弧缓慢旋转。
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool _hit = false;
  double? _dragged;
  double _threshold = 1;
  Future<void>? _refresh;
  late ScrollBehavior _behavior;

  bool get _refreshing => _refresh != null;

  Future<void> show() => _refresh ??= _run();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inherited = ScrollConfiguration.of(context);
    _behavior = inherited.copyWith(
      physics: _PullPhysics(this, parent: inherited.getScrollPhysics(context)),
    );
  }

  @override
  void dispose() {
    // 三个控制器都可能在动画中（下拉跟随、回弹、刷新转圈），先停再释放，
    // 否则 debug 下 mixin 的 active-ticker assert 会炸掉 TickerMode 监听器。
    _pull.stop();
    _bounce.stop();
    _spin.stop();
    _pull.dispose();
    _bounce.dispose();
    _spin.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    _dragged = null;
    setState(() {});
    unawaited(
      _pull.animateTo(
        1,
        duration: Motion.of(context, Motion.short),
        curve: Motion.standard,
      ),
    );
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        await _pull.animateTo(
          0,
          duration: Motion.of(context, Motion.medium),
          curve: Motion.exit,
        );
        if (mounted) setState(() => _refresh = null);
      }
    }
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 ||
        metrics.axisDirection != AxisDirection.down ||
        _refreshing) {
      return false;
    }
    final dragged = _dragged;
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null && metrics.extentBefore == 0) {
        _dragged = 0;
        _threshold = metrics.viewportDimension * _reach;
      }
      return false;
    }
    if (dragged == null) return false;
    switch (notification) {
      case OverscrollNotification(dragDetails: null) ||
          ScrollUpdateNotification(dragDetails: null) ||
          ScrollEndNotification():
        _release(dragged);
    }
    return false;
  }

  double _consume(ScrollMetrics position, double offset) {
    final dragged = _dragged;
    if (dragged == null || position.axisDirection != AxisDirection.down) {
      return 0;
    }
    final room = math.max(position.pixels - position.minScrollExtent, 0.0);
    final used = offset > room
        ? offset - room
        : (offset < 0 ? math.max(offset, -dragged) : 0.0);
    if (used == 0) return 0;
    _dragged = dragged + used;
    _pull.value = _dragged! / _threshold;
    return used;
  }

  void _release(double dragged) {
    _dragged = null;
    if (dragged >= _threshold) {
      unawaited(show());
      return;
    }
    unawaited(
      _pull.animateTo(
        0,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.exit,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          behavior: _behavior,
          child: Stack(
            children: [
              widget.child,
              Positioned.fill(
                top: widget.edgeOffset,
                child: IgnorePointer(
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _pull,
                      builder: (context, _) => _indicator(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _indicator(BuildContext context) {
    final pulled = _pull.value;
    if (pulled == 0 && !_refreshing) return const SizedBox.shrink();
    final reduced = Motion.reduced(context);
    // 到达阈值瞬间轻轻一弹；减弱动效时不弹。
    if (!reduced && !_refreshing && pulled >= 1) {
      if (!_hit) {
        _hit = true;
        _bounce.forward(from: 0);
      }
    } else if (pulled < .96) {
      _hit = false;
    }
    // 刷新中：开口细弧缓慢旋转，结束时停；减弱动效时静止。
    if (_refreshing && !reduced && !_spin.isAnimating) {
      _spin.repeat();
    } else if ((!_refreshing || reduced) && _spin.isAnimating) {
      _spin.stop();
    }
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Transform.translate(
        offset: Offset(
          0,
          pulled * (_displacement + _size) - _size,
        ),
        child: Opacity(
          opacity: _refreshing ? 1 : (pulled * 1.5).clamp(0, 1),
          child: AnimatedBuilder(
            animation: Listenable.merge([_bounce, _spin]),
            builder: (context, _) => Transform.rotate(
              angle: !reduced && _refreshing ? _spin.value * 2 * math.pi : 0,
              child: Transform.scale(
                scale: 1 + .10 * math.sin(_bounce.value * math.pi),
                child: CustomPaint(
                  size: const Size.square(_size),
                  painter: _ArcPainter(
                    progress: _refreshing ? 1 : pulled.clamp(0.0, 1.0),
                    // 固定走默认前景白（浅色主题自动转深），不跟随重点色。
                    color: colors.onSurface,
                    track: colors.onSurface
                        .withValues(alpha: highContrast ? .35 : .14),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 270° 开口细弧 + 中心点：下拉时弧随手势画出，刷新中整弧轻转。
class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.4;
    const start = -math.pi / 2;
    const sweep = 3 * math.pi / 2;
    final p = progress.clamp(0.0, 1.0);
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2 - 1;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, start, sweep, false, base);
    if (p > 0) {
      canvas.drawArc(
        rect,
        start,
        sweep * p,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(
      center,
      2.3 * (.55 + .45 * p),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// 与上游 2.0.4+116 完全一致：继承 ScrollPhysics，靠 ScrollConfiguration
/// 注入到 physics 链里。ScrollPhysics.applyPhysicsToUserOffset 的默认实现是
/// `parent?.applyPhysicsToUserOffset(...) ?? offset`，会逐层转发，所以即使
/// 调用方显式传了 AlwaysScrollableScrollPhysics，本类仍在链路中被调用。
class _PullPhysics extends ScrollPhysics {
  const _PullPhysics(this.state, {super.parent});
  final PullRefreshState state;

  @override
  _PullPhysics applyTo(ScrollPhysics? ancestor) =>
      _PullPhysics(state, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      super.applyPhysicsToUserOffset(
        position,
        offset - state._consume(position, offset),
      );
}
