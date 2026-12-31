import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'motion.dart';

/// 把「刚点下去的那张海报的屏幕矩形」交给随后的一次详情页打开用。
///
/// 海报卡片（[_PosterButton]）在 onTap 时记录自己的封面矩形；
/// [openDetail] 在推路由前 [ZoomOrigin.consume] 一次（700ms 内有效，用掉即清），
/// 没记录或过期就退回普通的 MaterialPageRoute 转场。
class ZoomOrigin {
  ZoomOrigin._();
  static Rect? _rect;
  static DateTime? _at;

  static void record(Rect rect) {
    if (rect.isEmpty) return;
    _rect = rect;
    _at = DateTime.now();
  }

  static Rect? consume() {
    final rect = _rect;
    final at = _at;
    _rect = null;
    _at = null;
    if (rect == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(milliseconds: 700)) {
      return null;
    }
    return rect;
  }
}

/// DawnUI · 07 Dimensions · Zoom Into（景深转场）的 Flutter 移植：
/// 点海报进详情时，整个详情页从被点海报的位置「等比放大」到整屏
/// （弹簧 stiffness 190 / damping 21，约 2.5% 过冲后落定），
/// 底下的网格同时被一层黑幕压暗（DawnUI：brightness 1 - deep*.55）；
/// 卡片圆角从海报圆角收到 0，飞行途中带浮起的投影（DawnUI 的 elev 随 k 抬高）。
///
/// 用 `opaque: false` 让底下的页面在转场（以及停留）期间可见；
/// 详情页本身不透明，落脚后正好盖住下层。
class ZoomIntoRoute<T> extends PageRoute<T> {
  ZoomIntoRoute({
    required this.builder,
    required this.fromRect,
    super.settings,
  });

  final WidgetBuilder builder;

  /// 起点的屏幕矩形（被点海报的封面区域，全局坐标）。
  final Rect fromRect;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 480);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 360);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final zoom = Motion.reduced(context)
        ? child
        : _ZoomIntoTransition(
            animation: animation,
            fromRect: fromRect,
            // 飞行由整页缩放接管视觉，关掉封面 Hero 的单独飞行，避免两张封面打架。
            child: HeroMode(enabled: false, child: child),
          );
    // 自定义 PageRoute 默认没有 iOS 边缘滑动返回；借系统 Cupertino 过渡挂上
    // 官方 _CupertinoBackGestureDetector。传 kAlwaysCompleteAnimation 关掉它
    // 自己的水平位移，跟手返回由上面的景深动画反向缩回接管。
    return CupertinoPageTransitionsBuilder().buildTransitions<T>(
      this,
      context,
      kAlwaysCompleteAnimation,
      secondaryAnimation,
      zoom,
    );
  }
}

/// 弹簧进度：DawnUI `spring(0, [190, 21])`，stiffness 190 / damping 21 / mass 1。
class _ZoomSpring extends Curve {
  const _ZoomSpring();
  static const double _seconds = .48;
  static final SpringSimulation _sim = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 190, damping: 21),
    0,
    1,
    0,
  );

  @override
  double transformInternal(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return _sim.x(t * _seconds);
  }
}

class _ZoomIntoTransition extends StatefulWidget {
  const _ZoomIntoTransition({
    required this.animation,
    required this.fromRect,
    required this.child,
  });

  final Animation<double> animation;
  final Rect fromRect;
  final Widget child;

  @override
  State<_ZoomIntoTransition> createState() => _ZoomIntoTransitionState();
}

class _ZoomIntoTransitionState extends State<_ZoomIntoTransition> {
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    _t = CurvedAnimation(
      parent: widget.animation,
      curve: const _ZoomSpring(),
    );
  }

  @override
  void dispose() {
    (_t as CurvedAnimation).dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final full = Offset.zero & size;
    final from = widget.fromRect;
    // 起始比例：整页缩到与被点海报「等高」，中心对准海报中心。
    final s0 = (from.height / size.height).clamp(0.05, 1.0);
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final raw = widget.animation.value;
        final fade = raw.clamp(0.0, 1.0);
        final t = _t.value;
        final s = s0 + (1 - s0) * t;
        final center = Offset.lerp(from.center, full.center, t)!;
        // 视觉圆角 14 → 0（本地坐标里要除以缩放比例，落到画面上才是固定像素）。
        final radius = ((1 - t).clamp(0.0, 1.0) * 14 / s).toDouble();
        // 飞行途中的浮起投影：中段最高，两端收掉。
        final lift = (t.clamp(0.0, 1.0) * (1 - t.clamp(0.0, 1.0)) * 4)
            .clamp(0.0, 1.0);
        return SizedBox.expand(
          child: Stack(
            children: [
              // 底下的网格被压暗（DawnUI：grid brightness 1 - deep*.55）。
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: .52 * fade),
                  ),
                ),
              ),
              Positioned.fill(
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.identity()
                    ..translate(center.dx, center.dy)
                    ..scale(s, s)
                    ..translate(-full.width / 2, -full.height / 2),
                  child: Opacity(
                    // 起手 12% 淡入，盖住「海报 → 迷你页」那一下尺寸差。
                    opacity: (raw / .12).clamp(0.0, 1.0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(radius),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: .45 * lift,
                            ),
                            blurRadius: 28 * lift,
                            offset: Offset(0, 12 * lift),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: widget.child,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
