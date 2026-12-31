import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'focus_ring.dart';

/// DawnUI «Download Ring» 下载进度环：
/// 按下「下载」→ 按钮宽度收缩成圆（0.4s cubic-bezier(.6,0,.3,1)，文字淡出），
/// 圆环扫完进度 → 对勾确认 → 稍后恢复原按钮。
class DownloadRingButton extends StatefulWidget {
  const DownloadRingButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.height,
    required this.fontSize,
    required this.iconSize,
    this.compact = false,
  });

  /// 语义标签 / 胶囊态文字（compact 时仅作语义标签）。
  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final double iconSize;

  /// true = 仅图标圆钮（手机底栏那枚）；false = 「⤓ 下载选集」胶囊。
  final bool compact;

  @override
  State<DownloadRingButton> createState() => _DownloadRingButtonState();
}

enum _Phase { idle, loading, done }

class _DownloadRingButtonState extends State<DownloadRingButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  _Phase _phase = _Phase.idle;
  Timer? _doneTimer;
  final _focus = FocusNode();
  bool _focused = false;
  bool _hovered = false;

  @override
  void dispose() {
    _doneTimer?.cancel();
    _focus.dispose();
    if (_c.isAnimating) _c.stop();
    _c.dispose();
    super.dispose();
  }

  void _press() {
    final callback = widget.onPressed;
    if (callback == null || _phase != _Phase.idle) return;
    callback();
    setState(() => _phase = _Phase.loading);
    void finish() {
      if (!mounted) return;
      setState(() => _phase = _Phase.done);
      _doneTimer?.cancel();
      _doneTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _phase = _Phase.idle);
      });
    }

    // 减弱动效：进度环不扫动画，直接到对勾。
    if (Motion.reduced(context)) {
      _c.value = 1;
      finish();
    } else {
      _c.forward(from: 0).whenComplete(finish);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final h = widget.height;
    final enabled = widget.onPressed != null;
    // secondaryContainer 在深色主题是「白 6%」、浅色是「黑 8%」的半透明底，
    // 必须保留它自带的透明度（之前误把 alpha 拉到 1 → 白底配浅灰图标，对比 1.1:1）。
    // 与「已追剧」的 FilledButton.tonal 同一套 tonal 配色：微透容器底 + onSecondaryContainer 图标。
    final fg = colors.onSecondaryContainer.withValues(alpha: enabled ? 1 : .38);
    final bg = colors.secondaryContainer;

    final Widget child;
    if (_phase == _Phase.idle) {
      child = widget.compact
          ? SizedBox(
              width: h,
              height: h,
              child: Icon(
                Icons.download_rounded,
                size: widget.iconSize,
                color: fg,
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded, size: widget.iconSize, color: fg),
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ],
              ),
            );
    } else if (_phase == _Phase.loading) {
      child = SizedBox(
        width: h,
        height: h,
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              size: Size.square(h * .56),
              painter: _RingPainter(
                progress: _c.value,
                color: fg,
                track: fg.withValues(alpha: .22),
              ),
            ),
          ),
        ),
      );
    } else {
      child = SizedBox(
        width: h,
        height: h,
        child: Center(
          child: Icon(Icons.check_rounded, size: h * .46, color: fg),
        ),
      );
    }

    // 键盘可达：FocusableActionDetector 让 Enter / Space 也能触发（HIG 44pt 之外，
    // 之前裸 GestureDetector 丢掉了焦点与激活能力）；桌面悬停加一层提亮反馈。
    final interactive = enabled && _phase == _Phase.idle;
    final reduced = Motion.reduced(context);
    final bgFinal = _hovered && enabled
        ? Color.alphaBlend(Colors.white.withValues(alpha: .12), bg)
        : bg;
    return Semantics(
      button: true,
      label: widget.label,
      child: FocusOutline(
        visible: focusVisible(_focused),
        radius: h / 2,
        child: FocusableActionDetector(
          enabled: enabled,
          focusNode: _focus,
          mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<Intent>(onInvoke: (_) => _press()),
          },
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: interactive ? _press : null,
            child: AnimatedSize(
              duration: reduced ? Duration.zero : const Duration(milliseconds: 400),
              curve: const Cubic(0.6, 0, 0.3, 1),
              child: AnimatedContainer(
                duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
                height: h,
                constraints: BoxConstraints(minWidth: h),
                decoration: BoxDecoration(
                  color: bgFinal,
                  borderRadius: BorderRadius.circular(h / 2),
                ),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 进度环：低对比轨道 + 圆头进度弧。
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * .1;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
