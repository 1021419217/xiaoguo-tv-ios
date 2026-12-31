import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI «Day Night» 日夜切换：
/// 白色太阳（8 条自转光线）滑到右侧、途中旋转 -30°；
/// 深色遮罩弹出来盖住太阳一角形成月牙，左侧空轨道浮现星星。
/// 0.6s cubic-bezier(.5,1.4,.5,1)。
///
/// 无障碍修正：
/// · 夜轨由 #1B1F25 提亮到 #333B48，并加一圈发丝描边——原来的深轨贴在
///   卡片 #2A2B2E 上对比只有 1.17:1，轨道边界几乎看不见；
/// · 星星从右侧（knob 目的地）挪到左侧空轨道——knob 滑到右边后正好
///   盖住旧星星位（死代码），挪到 knob 走后留下的左半区 x∈[3,35)；
/// · 太阳光线只在昼态且未开启「减弱动效」时自转，其余时刻停转。
class DayNightSwitch extends StatefulWidget {
  const DayNightSwitch({super.key, required this.night, this.onChanged});

  final bool night;
  final ValueChanged<bool>? onChanged;

  @override
  State<DayNightSwitch> createState() => _DayNightSwitchState();
}

class _DayNightSwitchState extends State<DayNightSwitch>
    with SingleTickerProviderStateMixin {
  static const _w = 60.0;
  static const _h = 28.0;
  static const _pad = 3.0;
  static const _knob = 22.0;
  static const _travel = 32.0;

  // 轨道色：昼 #B6BDC6 → 夜 #333B48（DawnUI #bdbdbd → #1a1a1a 的蓝灰版，
  // 夜侧比原 #1B1F25 提亮一档，配发丝描边保证在深色卡片上可见）。
  static const _trackDay = Color(0xFFB6BDC6);
  static const _trackNight = Color(0xFF333B48);

  /// 太阳光线 8s 一圈（DawnUI `spin 8s linear infinite`）。
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _spin.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
    _syncSpin();
  }

  @override
  void didUpdateWidget(DayNightSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.night != widget.night) _syncSpin();
  }

  /// 光线只在昼态（knob 在左）且未减弱动效时自转；
  /// 夜态淡出期间静止淡出即可，进了夜态就彻底停，不烧帧。
  void _syncSpin() {
    final shouldSpin = !_reduced && !widget.night;
    if (shouldSpin && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!shouldSpin && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    // 先停再释放：带着活动的 ticker 进 dispose 会触发 mixin 的 debug assert，
    // assert 中断导致 TickerMode 监听器没摘掉，后续每次 TickerMode 变化都空指针崩。
    if (_spin.isAnimating) _spin.stop();
    _spin.dispose();
    super.dispose();
  }

  Widget _star(double size, double left, double top) => Positioned(
    left: left,
    top: top,
    child: Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: widget.night,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onChanged == null
            ? null
            : () => widget.onChanged!(!widget.night),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: widget.night ? 1 : 0),
          duration: _reduced
              ? Duration.zero
              : const Duration(milliseconds: 600),
          curve: const Cubic(0.5, 1.4, 0.5, 1),
          builder: (context, t, _) {
            final tc = t.clamp(0.0, 1.0);
            final bg = Color.lerp(_trackDay, _trackNight, tc)!;
            // 发丝描边：昼态几乎无、夜态渐显，深色卡片上勾出轨道边界。
            final hairline = Color.lerp(
              Colors.white.withValues(alpha: 0.0),
              Colors.white.withValues(alpha: .22),
              tc,
            )!;
            // 遮罩延迟出场：0.18s 后才开始（DawnUI transition .5s .12s）。
            final maskT = ((t - 0.18) / 0.82).clamp(0.0, 1.0);
            return SizedBox(
              width: _w,
              height: _h,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // 轨道
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(_h / 2),
                        border: Border.all(color: hairline),
                      ),
                    ),
                  ),
                  // 夜间星星（浮现，位于左侧空轨道——knob 滑走后留下的区域）
                  Opacity(
                    opacity: maskT,
                    child: Stack(
                      children: [
                        _star(2.2, 9, 7),
                        _star(1.8, 16, 4.5),
                        _star(2.4, 22, 14),
                      ],
                    ),
                  ),
                  // 太阳 / 月亮 knob
                  Positioned(
                    left: _pad + _travel * tc,
                    top: _pad,
                    width: _knob,
                    height: _knob,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 太阳光线（昼态自转，夜态淡出）
                        Opacity(
                          opacity: (1 - tc).clamp(0.0, 1.0),
                          child: AnimatedBuilder(
                            animation: _spin,
                            builder: (context, _) => CustomPaint(
                              size: const Size.square(_knob),
                              painter: _SunRaysPainter(spin: _spin.value),
                            ),
                          ),
                        ),
                        // 白色太阳本体：滑行途中转 -30°。
                        Positioned.fill(
                          child: Transform.rotate(
                            angle: -30 * tc * math.pi / 180,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // 月牙遮罩：深色圆盖住太阳右上角，颜色跟夜轨一致。
                        Positioned(
                          left: 5,
                          top: -5,
                          child: Transform.scale(
                            scale: maskT,
                            child: Container(
                              width: 17,
                              height: 17,
                              decoration: const BoxDecoration(
                                color: _trackNight,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SunRaysPainter extends CustomPainter {
  _SunRaysPainter({required this.spin});

  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + spin * 2 * math.pi;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + dir * 12.6, center + dir * 15.4, paint);
    }
  }

  @override
  bool shouldRepaint(_SunRaysPainter old) => old.spin != spin;
}
