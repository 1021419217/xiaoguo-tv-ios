import 'package:flutter/material.dart';

/// dsh-Go `DshSurfaces.dark(graphite).chrome` 的单一参数出口。
/// 所有浮层圆钮（BarButton / GlassPillButton / GlassIconButton）从这里取，
/// 不各自写十六进制：烟灰 72% + 白 9% 发丝 + 顶高光白 12% + σ18 +
/// 黑 35%/模糊 24/下偏 8 与 黑 25%/模糊 3/下偏 1 两层外投影。
abstract final class DshChrome {
  static const smoke = Color(0xFF2D2E31);
  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);
  static const blurSigma = 18.0;
  static const size = 44.0;
  static const iconSize = 22.0;
  static const edgeInset = 12.0;

  static Color fill(BuildContext context, {bool active = true, bool emphasis = false}) {
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    final ink = Theme.of(context).colorScheme.onSurface;
    if (dark) {
      return smoke.withValues(alpha: emphasis && active ? 0.88 : active ? 0.72 : 0.40);
    }
    return white.withValues(alpha: emphasis && active ? 0.88 : active ? 0.70 : 0.40);
  }

  static Color hairline(BuildContext context) {
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    return dark
        ? white.withValues(alpha: 0.09)
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
  }

  static Color rim(BuildContext context) {
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    return dark ? white.withValues(alpha: 0.12) : white.withValues(alpha: 0.85);
  }

  static List<BoxShadow> shadows(BuildContext context) {
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    if (dark) {
      return const [
        BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8)),
        BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
      ];
    }
    final ink = Theme.of(context).colorScheme.onSurface;
    return [
      BoxShadow(color: ink.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8)),
      BoxShadow(color: ink.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1)),
    ];
  }

  /// 顶高光混进底色，不开第二层装饰、不盖住图标。
  static LinearGradient surfaceGradient(BuildContext context, {bool active = true, bool emphasis = false}) {
    final base = fill(context, active: active, emphasis: emphasis);
    final top = Color.lerp(base, rim(context), 0.55)!;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [top, base],
      stops: const [0, 0.45],
    );
  }
}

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
