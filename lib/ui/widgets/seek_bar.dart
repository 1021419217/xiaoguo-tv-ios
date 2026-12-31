import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerHoverEvent, PointerExitEvent;
import 'package:flutter/material.dart';

import '../player/player_surface.dart' show formatClock;
import 'contained_slider.dart';
import 'scrub_preview.dart';
import '../theme/app_theme.dart';

/// 播放器进度条：左侧「已播」、右侧「/ 总时长」，中间是胶囊形轨道。
///
/// 交互同时兼顾「单击选进度」和「按住拖动相对快进/快退」，用横向位移区分：
///   - 按下后几乎没移动就抬手（位移 < [_tapSlop]）→ 轻点：直接跳到按下位置；
///   - 按下后横向移动超过阈值 → 进入相对拖动：以按下那一刻的播放位置为基准，
///     手指移动多少就相对快进/快退多少，过程里绝不会跳到按下的落点。
/// 这样既保留「点哪跳哪」的习惯，又不会像原生 Slider 那样一碰就误跳。
///
/// 实现上 Slider 只负责绘制（手势被 AbsorbPointer 吞掉），手势由外层
/// Listener 统一处理。无障碍的增减仍走 Slider 自带的语义回调（绝对定位），
/// 不受影响。
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.value,
    required this.duration,
    required this.buffered,
    this.onStart,
    this.onChanged,
    this.onEnd,
    this.enabled = true,
    this.showTimes = true,
    this.thumbRadius = 6,
    this.height = 4,
  });

  /// 当前位置（毫秒）。
  final double value;

  /// 总时长（毫秒），未知时传 0。
  final double duration;

  /// 已缓冲位置（毫秒）。
  final double buffered;

  /// 手指按下（开始拖动）时回调，参数是按下瞬间的播放位置。
  final ValueChanged<double>? onStart;

  /// 拖动过程中回调，参数是「基准位置 + 相对位移」后的新位置。
  final ValueChanged<double>? onChanged;

  /// 松手时回调，参数是最终位置；调用方据此真正 seek。
  final ValueChanged<double>? onEnd;
  final bool enabled;

  /// 横屏底部已经单独放了时间，那边关掉，免得重复。
  final bool showTimes;
  final double thumbRadius;
  final double height;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// 绑定轨道区域，用于精确取可拖动宽度（不要把两侧时间文字算进去）。
  final GlobalKey _trackKey = GlobalKey();

  /// 拖动基准：按下那一刻的播放位置（毫秒）。
  double? _dragBase;

  /// 按下时手指的局部 x。
  double _startX = 0;

  /// 拖动过程中的最新目标位置（毫秒）。
  double? _dragValue;

  /// 是否处于拖动中（按下且 enabled）。
  bool _dragging = false;

  /// 本次手势是否已经超过阈值进入「相对拖动」。
  /// false 时抬手 = 轻点，跳到按下位置；true 时抬手 = 提交相对拖动结果。
  bool _moved = false;

  /// 桌面鼠标悬停在轨道上：显示目标时刻预览（不改变播放位置）。
  bool _hovering = false;
  double _hoverValue = 0;

  /// 判定「点按」还是「拖动」的横向位移阈值（逻辑像素）。
  /// 手指原地轻点的手抖通常在 2~3dp 内，8dp 足够区分、又不会让拖动发涩。
  static const double _tapSlop = 8.0;

  double get _max => widget.duration > 0 ? widget.duration : 1.0;

  RenderBox? get _trackBox {
    final ctx = _trackKey.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  void _handleDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    final box = _trackBox;
    if (box == null) return;
    _dragBase = widget.value.clamp(0.0, _max);
    _dragValue = _dragBase;
    _startX = box.globalToLocal(event.position).dx;
    _dragging = true;
    _moved = false;
    _hovering = false;
    widget.onStart?.call(_dragBase!);
  }

  /// 悬停：按指针在轨道上的绝对位置算预览时刻。
  void _handleHover(PointerHoverEvent event) {
    if (!widget.enabled || _dragging) return;
    final box = _trackBox;
    if (box == null || box.size.width <= 0) return;
    final inset = widget.thumbRadius + 1.0;
    final width = math.max(1.0, box.size.width - inset * 2);
    final x = (event.localPosition.dx - inset).clamp(0.0, width);
    final value = (x / width * _max).clamp(0.0, _max).toDouble();
    if (_hovering && (_hoverValue - value).abs() < 0.001) return;
    setState(() {
      _hovering = true;
      _hoverValue = value;
    });
  }

  void _handleHoverExit(PointerExitEvent event) {
    if (!_hovering) return;
    setState(() => _hovering = false);
  }

  void _handleMove(PointerMoveEvent event) {
    if (!_dragging || _dragBase == null) return;
    final box = _trackBox;
    if (box == null || box.size.width <= 0) return;
    // 左右各留一个拇指半径，和一个 padding，扣掉后才是真正可拖的轨道宽度。
    final inset = widget.thumbRadius + 1.0;
    final width = (box.size.width - inset * 2).clamp(1.0, box.size.width).toDouble();
    final dx = box.globalToLocal(event.position).dx - _startX;
    if (!_moved) {
      // 还没越过阈值：当作手指轻微抖动，不做相对拖动，保留「轻点」的可能。
      if (dx.abs() < _tapSlop) return;
      _moved = true;
    }
    final next = (_dragBase! + dx / width * _max).clamp(0.0, _max);
    _dragValue = next;
    widget.onChanged?.call(next);
  }

  void _finish(PointerEvent event) {
    if (!_dragging) return;
    _dragging = false;
    final box = _trackBox;
    if (!_moved && box != null && box.size.width > 0) {
      // 轻点：没移动就抬手 → 跳到按下的位置（绝对定位，「点哪跳哪」）。
      final inset = widget.thumbRadius + 1.0;
      final width = (box.size.width - inset * 2).clamp(1.0, box.size.width).toDouble();
      final ratio = ((_startX - inset) / width).clamp(0.0, 1.0);
      final target = (ratio * _max).clamp(0.0, _max);
      widget.onChanged?.call(target);
      widget.onEnd?.call(target);
    } else {
      // 拖动结束：提交相对拖动得到的位置。
      widget.onEnd?.call(_dragValue ?? _dragBase ?? 0.0);
    }
    _dragBase = null;
    _dragValue = null;
  }

  /// 被系统取消（来电/切后台等）：不触发轻点跳转，只收尾。
  void _cancel(PointerCancelEvent event) {
    if (!_dragging) return;
    _dragging = false;
    widget.onEnd?.call(_dragValue ?? _dragBase ?? 0.0);
    _dragBase = null;
    _dragValue = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final max = _max;
    final position = widget.value.clamp(0.0, max);
    // 拖动 / 悬停预览的几何：目标时刻 → 拇指中心在轨道内的 x。
    final box = _trackBox;
    final trackW = box?.size.width ?? 0.0;
    final inset = widget.thumbRadius + 1.0;
    final usable = math.max(1.0, trackW - inset * 2);
    final previewValue =
        (_dragging ? (_dragValue ?? _dragBase ?? position) : _hoverValue)
            .clamp(0.0, max)
            .toDouble();
    final previewAnchor = inset + previewValue / max * usable;
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: widget.height,
        // 左右各留一个拇指半径，滑到两端时圆点不会被切掉。
        padding: EdgeInsets.symmetric(horizontal: widget.thumbRadius + 1),
        activeTrackColor: AppTheme.playerInk(colors.brightness),
        inactiveTrackColor: Colors.white.withValues(alpha: .20),
        secondaryActiveTrackColor: Colors.white.withValues(alpha: .30),
        thumbColor: Colors.white,
        overlayShape: SliderComponentShape.noOverlay,
        // 默认 M3 拇指是「竖条 + 外圈」，这里换成干净的白点。
        thumbShape: RoundSliderThumbShape(
          enabledThumbRadius: widget.thumbRadius,
          elevation: 3,
          pressedElevation: 5,
        ),
        trackShape: const _CapsuleTrackShape(),
        tickMarkShape: SliderTickMarkShape.noTickMark,
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: SizedBox(
        height: 34,
        child: Row(
          children: [
            if (widget.showTimes) ...[
              _Time(
                text: formatClock(Duration(milliseconds: position.round())),
                bold: true,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    // Slider 只绘制、不接收手势；拖动全部由这里的 Listener 接管。
                    // MouseRegion 只负责桌面悬停预览。
                    child: MouseRegion(
                      onHover: _handleHover,
                      onExit: _handleHoverExit,
                      child: Listener(
                        key: _trackKey,
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _handleDown,
                        onPointerMove: _handleMove,
                        onPointerUp: _finish,
                        onPointerCancel: _cancel,
                        child: AbsorbPointer(
                          absorbing: true,
                          child: ContainedSlider(
                            slider: Slider(
                              value: position,
                              max: max,
                              secondaryTrackValue: widget.buffered.clamp(0, max),
                              semanticFormatterCallback: (v) => formatClock(
                                Duration(milliseconds: v.round()),
                              ),
                              // 保留无障碍语义回调：读屏的增/减仍按绝对值调节，
                              // 与手指拖动的相对语义分开，互不干扰。
                              onChangeStart: widget.enabled
                                  ? widget.onStart
                                  : null,
                              onChanged: widget.enabled
                                  ? widget.onChanged
                                  : null,
                              onChangeEnd: widget.onEnd,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // 拖动 / 悬停预览卡（DawnUI · Scrub Preview）：
                  // 浮在轨道上方，带弹簧滞后地跟着目标位置走。
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ScrubPreview(
                        visible: widget.enabled && (_dragging || _hovering),
                        anchorX: previewAnchor,
                        trackWidth: trackW,
                        inset: inset,
                        barHeight: widget.height,
                        label: formatClock(
                          Duration(milliseconds: previewValue.round()),
                        ),
                        showGhost: widget.enabled && _hovering && !_dragging,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.showTimes) ...[
              const SizedBox(width: 8),
              _Time(
                text: '/ ${formatClock(Duration(milliseconds: widget.duration.round()))}',
                dim: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Time extends StatelessWidget {
  const _Time({required this.text, this.bold = false, this.dim = false});

  final String text;
  final bool bold;
  final bool dim;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    style: TextStyle(
      color: Colors.white.withValues(alpha: dim ? .52 : .92),
      fontSize: 12,
      height: 1,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      letterSpacing: .2,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// 纯胶囊轨道：两端全圆角，不画 M3 的停靠点，也不随拖动变粗。
class _CapsuleTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const _CapsuleTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.isEmpty) return;
    final canvas = context.canvas;
    final radius = Radius.circular(rect.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = sliderTheme.inactiveTrackColor ?? const Color(0x33FFFFFF),
    );
    final buffered = secondaryOffset?.dx;
    if (buffered != null && buffered > rect.left) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(rect.left, rect.top, buffered, rect.bottom),
          radius,
        ),
        Paint()
          ..color =
              sliderTheme.secondaryActiveTrackColor ?? const Color(0x66FFFFFF),
      );
    }
    final activeRight = thumbCenter.dx.clamp(rect.left, rect.right);
    if (activeRight > rect.left) {
      final active = sliderTheme.activeTrackColor ?? Colors.white;
      final span = Rect.fromLTRB(rect.left, rect.top, activeRight, rect.bottom);
      canvas.drawRRect(
        RRect.fromRectAndRadius(span, radius),
        Paint()
          ..shader = LinearGradient(
            colors: [active.withValues(alpha: .72), active],
          ).createShader(span),
      );
    }
  }
}
