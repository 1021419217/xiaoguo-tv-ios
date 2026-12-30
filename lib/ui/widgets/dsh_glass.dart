// 材质源码来源：https://github.com/ccch1mneyyy/dsh-Go
// 文件 app/lib/ui/theme/glass.dart 与 app/lib/themes/surfaces.dart（GlassSurface / _GlassEdgePainter / _GlassShadowPainter）。
// 本文件按用户「照搬源码」要求原样移植 GlassSurface 绘制结构与参数；仅将模糊滤镜类型替换为 Flutter 稳定版
// `ui.ImageFilter`（含原版 _saturate(1.2) 饱和度矩阵与 compose），BackdropFilter 使用稳定 `filter:` 参数，
// 并补齐最小项目内依赖接线（见文末说明）。字体与图标包不随本文件引入。

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

typedef GlassFinish = ({
  ShapeBorder shape,
  GlassStyle style,
  TextDirection? direction,
  Color fill,
  ui.ImageFilter? filter,
});

extension GlassFinishPainters on GlassFinish {
  CustomPainter get edge => _GlassEdgePainter(
    shape: shape,
    hairline: style.hairline,
    hairlineWidth: style.hairlineWidth,
    rim: style.rim,
    textDirection: direction,
  );

  CustomPainter? get shadow => style.shadows.isEmpty
      ? null
      : _GlassShadowPainter(shape: shape, shadows: style.shadows, textDirection: direction);
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.tier = GlassTier.card,
    this.borderRadius,
    this.circle = false,
    this.stadium = false,
    this.padding,
    this.blur,
    this.grouped = false,
    this.settled,
    this.style,
    this.onTap,
    this.onLongPress,
    this.child,
  }) : assert(!(circle && stadium), 'circle 与 stadium 只能二选一' /* l10n:keep developer-only assertion */);

  /// 材质层级,决定默认的填充 / 模糊 / 阴影 / 圆角。
  final GlassTier tier;

  /// 连续圆角半径。缺省按层级:chrome / sheet 用 xl(28)、card 用 md(14)、
  /// pill 用胶囊。
  final BorderRadiusGeometry? borderRadius;

  /// 圆形(顶栏圆钮、发送键底座)。
  final bool circle;

  /// 胶囊(半径永远等于高度一半)。
  final bool stadium;

  final EdgeInsetsGeometry? padding;

  /// 强制开 / 关模糊。null = 跟随层级默认值与主题总开关。
  final bool? blur;

  /// 与同一 `BackdropGroup` 下的其他玻璃共享一次背景采样。
  final bool grouped;

  /// 会动的玻璃(升起、被拖动的弹层)。0 = 在动:不采样背景,用不透明填充。
  /// 停稳后走向 1:模糊立刻开,藏在近乎不透明的填充后面,填充渐变回玻璃,所以
  /// 模糊出现时不跳。和 `blur: false` 不同,切换时模糊层留在树里,子树不重建。
  /// null = 一直是玻璃。
  final double? settled;

  /// 覆盖主题给的材质(极少用;例如审批卡要换警示色描边)。
  final GlassStyle? style;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? child;

  BorderRadiusGeometry get _radius =>
      borderRadius ??
      switch (tier) {
        GlassTier.chrome || GlassTier.sheet => AppShape.radiusXl,
        GlassTier.card => AppShape.radiusMd,
        GlassTier.pill => AppShape.radiusLg,
      };

  bool get _isStadium => stadium || (!circle && borderRadius == null && tier == GlassTier.pill);

  ShapeBorder _shapeFor(DshThemeStyle themeStyle, TextDirection? textDirection) {
    if (circle) return const CircleBorder();
    if (_isStadium) return const StadiumBorder();
    if (themeStyle.pack == null) return RoundedSuperellipseBorder(borderRadius: _radius);
    final resolved = _radius.resolve(textDirection);
    final scaled = borderRadius == null && tier == GlassTier.card
        ? BorderRadius.all(Radius.circular(themeStyle.cardRadius))
        : resolved;
    return themeStyle.shapeFor(scaled);
  }

  GlassFinish resolveFinish(BuildContext context) {
    final surfaces = DshSurfaces.of(context);
    final themeStyle = DshThemeStyle.of(context);
    final s = style ?? surfaces.glass(tier);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final reduce = !surfaces.blurEnabled || highContrast || uiTraceNoBlur;
    final useBlur = !reduce && (blur ?? s.blurs);
    if (uiTraceEnabled) {
      uiTrace('glass', 'build', {'tier': tier.name, 'blur': useBlur, 'grouped': grouped});
    }
    final fill = useBlur
        ? Color.lerp(s.fallbackFill, s.fill, settled ?? 1)!
        : (reduce || s.blurs ? s.fallbackFill : s.fill);
    final textDirection = Directionality.maybeOf(context);
    return (
      shape: _shapeFor(themeStyle, textDirection),
      style: s,
      direction: textDirection,
      fill: fill,
      filter: useBlur ? _filterFor(s.blurs ? s.blurSigma : 14, s.saturation) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final finish = resolveFinish(context);
    final shape = finish.shape;
    final config = finish.filter;
    final useBlur = config != null;
    final tappable = onTap != null || onLongPress != null;

    Widget content = child ?? const SizedBox.shrink();
    if (padding != null) content = Padding(padding: padding!, child: content);
    if (tappable) {
      // Press feedback on the content when blurring: scaling a surface that
      // blurs would re-sample what is behind it at a new size every frame.
      // Non-blurring cards and pills scale as a whole shell below.
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: shape,
          // A tap felt light, a long press firmer, unless the handler feels its own way.
          onTap: feelTap(onTap),
          onLongPress: feelPress(onLongPress),
          // InkWell's own long-press buzz would come on top of it.
          enableFeedback: onLongPress == null,
          child: useBlur ? Pressable(behavior: HitTestBehavior.translucent, child: content) : content,
        ),
      );
    }

    content = CustomPaint(
      foregroundPainter: finish.edge,
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: shape, color: finish.fill),
        child: content,
      ),
    );

    if (config != null) {
      content = BackdropFilter(filter: config, child: content);
      content = _clip(content, shape);
    }

    if (finish.shadow case final painter?) {
      content = CustomPaint(painter: painter, child: content);
    }
    if (tappable && !useBlur) {
      content = Pressable(behavior: HitTestBehavior.translucent, child: content);
    }
    return content;
  }

  Widget _clip(Widget child, ShapeBorder shape) {
    if (circle) return ClipOval(child: child);
    if (_isStadium) {
      return ClipRRect(borderRadius: const BorderRadius.all(Radius.circular(999)), child: child);
    }
    return ClipPath(clipper: ShapeBorderClipper(shape: shape), child: child);
  }

  /// Maximum Gaussian blur sigma used on desktop Skia (20px physical radius at 2x DPR),
  /// keeping frosted glass crisp while cutting wide-kernel GPU bandwidth.
  static const double desktopSkiaMaxBlurSigma = 10.0;

  static bool get _useDesktopSkiaFilter => isDesktop;

  static final _filters = <(double, double, bool), ui.ImageFilter>{};

  static ui.ImageFilter _filterFor(double sigma, double saturation) {
    final desktopSkia = _useDesktopSkiaFilter;
    final effectiveSigma = desktopSkia ? math.min(sigma, desktopSkiaMaxBlurSigma) : sigma;
    final effectiveSaturation = desktopSkia ? 1.0 : saturation;
    final key = (effectiveSigma, effectiveSaturation, desktopSkia);
    final cached = _filters[key];
    if (cached != null) return cached;
    if (_filters.length >= 32) _filters.clear();
    // On desktop Skia, bounded per-pill blurs prevent BackdropGroup pass sharing
    // and the saturation ColorFilter adds a second offscreen FBO pass per surface.
    final blur = ui.ImageFilter.blur(
      sigmaX: effectiveSigma,
      sigmaY: effectiveSigma,
      tileMode: ui.TileMode.clamp,
    );
    final config = effectiveSaturation == 1
        ? blur
        : ui.ImageFilter.compose(
            outer: ui.ColorFilter.matrix(_saturate(effectiveSaturation)),
            inner: blur,
          );
    return _filters[key] = config;
  }

  /// 保亮度的饱和度矩阵(Rec. 709 权重)。
  static List<double> _saturate(double s) {
    final r = 0.2126 * (1 - s);
    final g = 0.7152 * (1 - s);
    final b = 0.0722 * (1 - s);
    return <double>[
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0, //
      r, g, b + s, 0, 0, //
      0, 0, 0, 1, 0, //
    ];
  }
}

final _glassPaths = <(ShapeBorder, Rect, TextDirection?), Path>{};
final _glassShadowClips = <(ShapeBorder, Rect, int, TextDirection?), Path>{};
const _glassPathCacheLimit = 64;

/// Returns an exact [RRect] for shapes whose outline is a rounded rectangle (so Skia
/// can run analytic GPU RRect stroke/clip shaders), or null for superellipses/custom paths.
RRect? _exactRRectFor(ShapeBorder shape, Rect rect, TextDirection? textDirection) {
  if (shape is CircleBorder) {
    final diameter = rect.shortestSide;
    return RRect.fromRectAndRadius(
      Rect.fromCenter(center: rect.center, width: diameter, height: diameter),
      Radius.circular(diameter / 2),
    );
  }
  if (shape is StadiumBorder) {
    return RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2));
  }
  if (shape is RoundedRectangleBorder) {
    return shape.borderRadius.resolve(textDirection).toRRect(rect);
  }
  return null;
}

/// Returns an [RRect] suitable for Skia's GPU analytical nine-patch shadow blur shader.
/// For blurred shadows, approximating a superellipse with its matching RRect avoids CPU
/// software path-blur rasterization and is visually indistinguishable under MaskFilter.blur.
RRect? _shadowRRectFor(ShapeBorder shape, Rect rect, TextDirection? textDirection) {
  if (_exactRRectFor(shape, rect, textDirection) case final rrect?) return rrect;
  if (shape is RoundedSuperellipseBorder) {
    return shape.borderRadius.resolve(textDirection).toRRect(rect);
  }
  return null;
}

Path _cachedOuterPath(ShapeBorder shape, Rect rect, TextDirection? textDirection) {
  final key = (shape, rect, textDirection);
  final cached = _glassPaths.remove(key);
  if (cached != null) {
    _glassPaths[key] = cached;
    return cached;
  }
  final path = shape.getOuterPath(rect, textDirection: textDirection);
  if (_glassPaths.length >= _glassPathCacheLimit) _glassPaths.remove(_glassPaths.keys.first);
  _glassPaths[key] = path;
  return path;
}

Path _cachedShadowClipPath(ShapeBorder shape, Rect rect, double extent, TextDirection? textDirection) {
  final extentKey = (extent * 4).ceil();
  final key = (shape, rect, extentKey, textDirection);
  final cached = _glassShadowClips.remove(key);
  if (cached != null) {
    _glassShadowClips[key] = cached;
    return cached;
  }
  final outer = rect.inflate(extentKey / 4 + 2);
  final path = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(outer);
  if (_exactRRectFor(shape, rect, textDirection) case final rrect?) {
    path.addRRect(rrect);
  } else {
    path.addPath(_cachedOuterPath(shape, rect, textDirection), Offset.zero);
  }
  if (_glassShadowClips.length >= _glassPathCacheLimit) _glassShadowClips.remove(_glassShadowClips.keys.first);
  _glassShadowClips[key] = path;
  return path;
}

/// 发丝描边 + 顶边高光。描边画在形状内侧,裁剪时不会被切掉一半。
class _GlassEdgePainter extends CustomPainter {
  _GlassEdgePainter({
    required this.shape,
    required this.hairline,
    required this.hairlineWidth,
    required this.rim,
    required this.textDirection,
  });

  final ShapeBorder shape;
  final Color hairline;
  final double hairlineWidth;
  final Color rim;
  final TextDirection? textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final width = math.max(hairlineWidth, 0.5);
    final insetRect = rect.deflate(width / 2);
    final desktopSkia = GlassSurface._useDesktopSkiaFilter;
    final exactRRect = desktopSkia ? _exactRRectFor(shape, insetRect, textDirection) : null;
    final path = exactRRect == null ? _cachedOuterPath(shape, insetRect, textDirection) : null;
    if (hairline.a > 0) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = hairline;
      if (exactRRect != null) {
        canvas.drawRRect(exactRRect, stroke);
      } else {
        canvas.drawPath(path!, stroke);
      }
    }
    if (rim.a > 0) {
      final highlight = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(width, 0.8)
        ..shader = desktopSkia
            ? ui.Gradient.linear(
                Offset(0, rect.top),
                Offset(0, rect.top + rect.height * 0.45),
                [rim, rim.withValues(alpha: 0)],
              )
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [rim, rim.withValues(alpha: 0)],
                stops: const [0, 0.45],
              ).createShader(rect);
      if (exactRRect != null) {
        canvas.drawRRect(exactRRect, highlight);
      } else {
        canvas.drawPath(path!, highlight);
      }
    }
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.shape != shape ||
      old.hairline != hairline ||
      old.hairlineWidth != hairlineWidth ||
      old.rim != rim ||
      old.textDirection != textDirection;
}

/// 只在形状外部画的投影。
class _GlassShadowPainter extends CustomPainter {
  _GlassShadowPainter({required this.shape, required this.shadows, required this.textDirection});

  final ShapeBorder shape;
  final List<BoxShadow> shadows;
  final TextDirection? textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    var extent = 0.0;
    for (final s in shadows) {
      extent = math.max(extent, s.blurRadius * 2 + s.spreadRadius.abs() + s.offset.distance);
    }
    final desktopSkia = GlassSurface._useDesktopSkiaFilter;
    final outside = desktopSkia
        ? _cachedShadowClipPath(shape, rect, extent, textDirection)
        : (Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(extent + 2))
            ..addPath(_cachedOuterPath(shape, rect, textDirection), Offset.zero));
    canvas.save();
    canvas.clipPath(outside);
    for (final s in shadows) {
      final shadowRect = rect.shift(s.offset).inflate(s.spreadRadius);
      final paint = s.toPaint();
      final rrect = desktopSkia ? _shadowRRectFor(shape, shadowRect, textDirection) : null;
      if (rrect != null) {
        canvas.drawRRect(rrect, paint);
      } else {
        canvas.drawPath(_cachedOuterPath(shape, shadowRect, textDirection), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter old) =>
      old.shape != shape || !_sameShadows(old.shadows, shadows) || old.textDirection != textDirection;

  static bool _sameShadows(List<BoxShadow> a, List<BoxShadow> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}


// ---------------------------------------------------------------------------
// 最小依赖接线：仅替换 dsh-Go 项目内部基础设施引用，绘制逻辑与参数原样照搬。
// ---------------------------------------------------------------------------

/// dsh-Go `desktop/platform.dart` 的 isDesktop：本 App 浮层 chrome 只用于移动/iOS/桌面 Flutter 自绘，
/// 返回 false 走原版非 Skia-desktop 分支（与 iOS/Android 完全一致）。
bool get isDesktop => false;

bool get uiTraceNoBlur => false;
bool get uiTraceEnabled => false;
void uiTrace(String category, String event, Map<String, Object?> detail) {}

VoidCallback? feelTap(VoidCallback? onTap) => onTap;
VoidCallback? feelPress(VoidCallback? onTap) => onTap;

/// 对应 dsh-Go `GlassStyle`（app_lib_themes_surfaces.dart）：字段名与默认值与原版一致。
enum GlassTier { chrome, sheet, card, pill }

@immutable
class GlassStyle {
  const GlassStyle({
    required this.fill,
    required this.fallbackFill,
    required this.hairline,
    required this.rim,
    this.blurSigma = 0,
    this.saturation = 1,
    this.hairlineWidth = 0.5,
    this.shadows = const [],
  });

  final Color fill;
  final Color fallbackFill;
  final Color hairline;
  final double hairlineWidth;
  final Color rim;
  final double blurSigma;
  final double saturation;
  final List<BoxShadow> shadows;

  bool get blurs => blurSigma > 0;
}

/// dsh-Go `AppShape`（app_lib_ui_theme_shapes.dart）的圆角常量。
abstract final class AppShape {
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const radiusMd = BorderRadius.all(Radius.circular(md));
  static const radiusLg = BorderRadius.all(Radius.circular(lg));
  static const radiusXl = BorderRadius.all(Radius.circular(xl));
}

/// dsh-Go `DshThemeStyle` 最小适配：pack 为 null 时原版走 RoundedSuperellipseBorder。
class DshThemeStyle {
  const DshThemeStyle();

  Object? get pack => null;
  double get cardRadius => AppShape.md;
  BorderRadiusGeometry shapeFor(BorderRadius resolved) =>
      RoundedSuperellipseBorder(borderRadius: resolved);

  static DshThemeStyle of(BuildContext context) => const DshThemeStyle();
}

/// dsh-Go `DshSurfaces` 材质表：chrome/card/pill 参数逐字照搬
/// app_lib_themes_surfaces.dart 中 `DshSurfaces.dark`（第 292-324 行）。
class DshSurfaces {
  const DshSurfaces();

  static const Color smoke = Color(0xFF2D2E31);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  bool get blurEnabled => true;

  GlassStyle glass(GlassTier tier) {
    switch (tier) {
      case GlassTier.chrome:
        return GlassStyle(
          fill: smoke.withValues(alpha: 0.72),
          fallbackFill: smoke.withValues(alpha: 0.97),
          hairline: white.withValues(alpha: 0.09),
          rim: white.withValues(alpha: 0.12),
          blurSigma: 18,
          saturation: 1.2,
          shadows: const [
            BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8)),
            BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
          ],
        );
      case GlassTier.sheet:
        return GlassStyle(
          fill: const Color(0xFF1E1F21).withValues(alpha: 0.86),
          fallbackFill: const Color(0xFF1E1F21),
          hairline: white.withValues(alpha: 0.08),
          rim: white.withValues(alpha: 0.10),
          blurSigma: 24,
          saturation: 1.2,
          shadows: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 32, offset: Offset(0, 8)),
          ],
        );
      case GlassTier.card:
        return GlassStyle(
          fill: white.withValues(alpha: 0.05),
          fallbackFill: white.withValues(alpha: 0.06),
          hairline: white.withValues(alpha: 0.07),
          rim: white.withValues(alpha: 0.06),
        );
      case GlassTier.pill:
        return GlassStyle(
          fill: white.withValues(alpha: 0.06),
          fallbackFill: white.withValues(alpha: 0.07),
          hairline: white.withValues(alpha: 0.08),
          rim: white.withValues(alpha: 0.08),
        );
    }
  }

  static DshSurfaces of(BuildContext context) => const DshSurfaces();
}

/// 对应 dsh-Go `Pressable` 在 GlassSurface 内的位置：位于填充层 DecoratedBox 内部、
/// 只缩放图标/文字内容，绝不缩放玻璃模糊层与外投影（避免模糊每帧重采样）。
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    this.behavior = HitTestBehavior.opaque,
    required this.child,
  });

  final HitTestBehavior behavior;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: widget.behavior,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: Motion.of(context, Motion.short),
        curve: Motion.standard,
        child: widget.child,
      ),
    );
  }
}
