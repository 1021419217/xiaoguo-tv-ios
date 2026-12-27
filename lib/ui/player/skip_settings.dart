import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../drama_skip_range.dart';
import '../../playback_session.dart';
import '../theme/app_theme.dart';
import 'player_surface.dart';

/// 本地化占位符替换，兼容上游 tr() 文案调用。
String _tr(String text, [List<Object?> args = const []]) {
  var out = text;
  for (var i = 0; i < args.length; i++) {
    out = out.replaceAll('{$i}', '${args[i]}');
  }
  return out;
}


String skipRangeSummary(DramaSkipRange range) {
  if (range.isEmpty) return _tr('未设置');
  if (range.introSeconds > 0 && range.outroSeconds > 0) {
    return _tr('片头 {0} · 片尾 {1}', [
      formatSkipClock(range.introSeconds),
      formatSkipClock(range.outroSeconds),
    ]);
  }
  if (range.introSeconds > 0) {
    return _tr('片头 {0}', [formatSkipClock(range.introSeconds)]);
  }
  return _tr('片尾 {0}', [formatSkipClock(range.outroSeconds)]);
}

({double intro, double outro}) skipTrackFractions(
  DramaSkipRange range,
  Duration duration,
) {
  final total = duration.inSeconds;
  if (total <= 0) return (intro: 0.0, outro: 0.0);
  final introSec = effectiveIntroSeconds(
    introSeconds: range.introSeconds,
    durationSeconds: total,
  );
  final trigger = outroTriggerSeconds(
    introSeconds: range.introSeconds,
    outroSeconds: range.outroSeconds,
    durationSeconds: total,
  );
  return (
    intro: introSec > 0 ? (introSec / total).clamp(0.0, 1.0) : 0.0,
    outro: trigger != null ? ((total - trigger) / total).clamp(0.0, 1.0) : 0.0,
  );
}

class SkipProgressTrackShape extends RoundedRectSliderTrackShape {
  const SkipProgressTrackShape({
    this.introFraction = 0,
    this.outroFraction = 0,
    this.markerColor,
  });

  final double introFraction;
  final double outroFraction;
  final Color? markerColor;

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
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    if (introFraction <= 0 && outroFraction <= 0) return;
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.width <= 0 || rect.height <= 0) return;
    final base =
        markerColor ??
        (sliderTheme.activeTrackColor ?? Colors.white).withValues(alpha: .48);
    final paint = Paint()..color = base;
    final tickPaint = Paint()..color = Colors.white.withValues(alpha: .9);
    final radius = Radius.circular(rect.height / 2);
    final tickHeight = rect.height + 4;
    final tickTop = rect.center.dy - tickHeight / 2;
    if (introFraction > 0) {
      final width = (rect.width * introFraction.clamp(0.0, 1.0)).clamp(
        0.0,
        rect.width,
      );
      if (width > 0) {
        context.canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rect.left, rect.top, width, rect.height),
            radius,
          ),
          paint,
        );
        context.canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rect.left + width - 1, tickTop, 2, tickHeight),
            const Radius.circular(1),
          ),
          tickPaint,
        );
      }
    }
    if (outroFraction > 0) {
      final width = (rect.width * outroFraction.clamp(0.0, 1.0)).clamp(
        0.0,
        rect.width,
      );
      if (width > 0) {
        final start = rect.right - width;
        context.canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(start, rect.top, width, rect.height),
            radius,
          ),
          paint,
        );
        context.canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(start - 1, tickTop, 2, tickHeight),
            const Radius.circular(1),
          ),
          tickPaint,
        );
      }
    }
  }
}

class SkipTimelineBar extends StatelessWidget {
  const SkipTimelineBar({
    super.key,
    required this.range,
    required this.position,
    required this.duration,
    this.height = 6,
  });

  final DramaSkipRange range;
  final Duration position;
  final Duration duration;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final totalMs = duration.inMilliseconds;
    final progress = totalMs > 0
        ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final fractions = skipTrackFractions(range, duration);
    final introColor = AppTheme.playerInk(colors.brightness);
    final outroColor = colors.tertiary;
    final ink = colors.onSurface;
    return SizedBox(
      height: height + 6,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final introWidth = width * fractions.intro;
          final outroWidth = width * fractions.outro;
          final markerX = width * progress;
          final radius = BorderRadius.circular(height / 2);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: .14),
                  borderRadius: radius,
                ),
              ),
              if (totalMs > 0 && progress > 0)
                Container(
                  width: markerX,
                  height: height,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: .28),
                    borderRadius: radius,
                  ),
                ),
              if (introWidth > 0)
                Positioned(
                  left: 0,
                  width: introWidth.clamp(4.0, width),
                  child: Container(
                    height: height,
                    decoration: BoxDecoration(
                      color: introColor.withValues(alpha: .88),
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(height / 2),
                        right: Radius.circular(
                          fractions.intro >= 1 ? height / 2 : 2,
                        ),
                      ),
                    ),
                  ),
                ),
              if (outroWidth > 0)
                Positioned(
                  right: 0,
                  width: outroWidth.clamp(4.0, width),
                  child: Container(
                    height: height,
                    decoration: BoxDecoration(
                      color: outroColor.withValues(alpha: .88),
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(
                          fractions.outro >= 1 ? height / 2 : 2,
                        ),
                        right: Radius.circular(height / 2),
                      ),
                    ),
                  ),
                ),
              if (totalMs > 0)
                Positioned(
                  left: (markerX - 1.5).clamp(
                    0.0,
                    (width - 3).clamp(0.0, width),
                  ),
                  child: Container(
                    width: 3,
                    height: height + 6,
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(1.5),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66000000), blurRadius: 3),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class SkipSettingsList extends StatelessWidget {
  const SkipSettingsList({
    super.key,
    required this.session,
    required this.onFailure,
    this.onFeedback,
  });

  final PlaybackSession session;
  final VoidCallback onFailure;
  final ValueChanged<String>? onFeedback;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
    child: SkipSettingsPanel(
      session: session,
      onFailure: onFailure,
      onFeedback: onFeedback,
    ),
  );
}

class SkipSettingsPanel extends StatefulWidget {
  const SkipSettingsPanel({
    super.key,
    required this.session,
    required this.onFailure,
    this.overlay = false,
    this.desktopMenu = false,
    this.onFeedback,
  });

  final PlaybackSession session;
  final VoidCallback onFailure;
  final bool overlay;
  final bool desktopMenu;
  final ValueChanged<String>? onFeedback;

  @override
  State<SkipSettingsPanel> createState() => _SkipSettingsPanelState();
}

class _SkipSettingsPanelState extends State<SkipSettingsPanel> {
  int? _previewIntro;
  int? _previewOutro;

  PlaybackSession get session => widget.session;

  Future<void> _apply(Future<void> Function() change, [String? message]) async {
    try {
      await change();
      if (message != null) widget.onFeedback?.call(message);
    } catch (_) {
      widget.onFailure();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => PlaybackProgressBuilder(
      player: session.player,
      listenBuffer: false,
      minInterval: const Duration(milliseconds: 500),
      builder: (context) {
        final overlay = widget.overlay;
        final desktopMenu = widget.desktopMenu;
        final colors = Theme.of(context).colorScheme;
        final state = session.player.state;
        final duration = state.duration;
        final totalSeconds = duration.inSeconds;
        final hasDuration = totalSeconds > 0;
        final actualRange = session.skipRange;
        final range = _previewIntro == null && _previewOutro == null
            ? actualRange
            : actualRange.copyWith(
                introSeconds: _previewIntro,
                outroSeconds: _previewOutro,
              );
        final introEffective = effectiveIntroSeconds(
          introSeconds: range.introSeconds,
          durationSeconds: totalSeconds,
        );
        final outroTrigger = outroTriggerSeconds(
          introSeconds: range.introSeconds,
          outroSeconds: range.outroSeconds,
          durationSeconds: totalSeconds,
        );
        final introIgnored =
            hasDuration && range.introSeconds > 0 && introEffective == 0;
        final outroIgnored =
            hasDuration && range.outroSeconds > 0 && outroTrigger == null;
        final cardColor = overlay
            ? Colors.white.withValues(alpha: .07)
            : colors.surfaceContainerHigh.withValues(alpha: .72);
        final muted = colors.onSurfaceVariant;
        const divider = Divider(height: 1, thickness: 1, color: Colors.white12);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            if (!desktopMenu)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _tr('仅对当前剧集生效'),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  _ResetPill(
                    enabled: range.enabled,
                    onPressed: () =>
                        _apply(session.clearSkipRange, _tr('已关闭跳过片头片尾')),
                  ),
                ],
              ),
            _TimelinePreview(
              range: range,
              position: state.position,
              duration: duration,
              introEffective: introEffective,
              outroTrigger: outroTrigger,
              introIgnored: introIgnored,
              outroIgnored: outroIgnored,
              cardColor: desktopMenu ? null : cardColor,
              onPreview: (nextIntro, nextOutro) => setState(() {
                _previewIntro = nextIntro;
                _previewOutro = nextOutro;
              }),
              onChanged: (next) {
                setState(() {
                  _previewIntro = null;
                  _previewOutro = null;
                });
                _apply(() => session.setSkipRange(next));
              },
            ),
            _SkipCard(
              desktopMenu: desktopMenu,
              icon: Icons.first_page_rounded,
              accent: AppTheme.playerInk(colors.brightness),
              title: _tr('跳过片头'),
              seconds: range.introSeconds,
              detail: introIgnored
                  ? _tr('当前集较短，片头跳过暂不生效')
                  : range.introSeconds > 0
                  ? _tr('每集从 {0} 开始播放', [formatSkipClock(range.introSeconds)])
                  : null,
              warning: introIgnored,
              captureLabel: _tr('设为当前'),
              canCapture: session.ready,
              cardColor: cardColor,
              onStep: (delta) => _apply(
                () => session.setIntroSeconds(
                  session.skipRange.introSeconds + delta,
                ),
              ),
              onCapture: () {
                final seconds = session.captureIntroSeconds();
                _apply(
                  () => session.setIntroSeconds(seconds),
                  seconds > 0
                      ? _tr('已设片头 {0}', [formatSkipClock(seconds)])
                      : _tr('已关闭跳过片头'),
                );
              },
              onClear: () =>
                  _apply(() => session.setIntroSeconds(0), _tr('已关闭跳过片头')),
            ),
            if (desktopMenu) divider,
            _SkipCard(
              desktopMenu: desktopMenu,
              icon: Icons.last_page_rounded,
              accent: desktopMenu ? AppTheme.playerInk(colors.brightness) : colors.tertiary,
              title: _tr('跳过片尾'),
              seconds: range.outroSeconds,
              detail: outroIgnored
                  ? _tr('剩余正片不足，片尾跳过暂不生效')
                  : outroTrigger != null
                  ? _tr('播至 {0} 自动下一集', [formatSkipClock(outroTrigger)])
                  : range.outroSeconds > 0
                  ? _tr('按距结尾时长计算')
                  : null,
              warning: outroIgnored,
              captureLabel: _tr('设为当前'),
              canCapture: session.ready && hasDuration,
              cardColor: cardColor,
              onStep: (delta) => _apply(
                () => session.setOutroSeconds(
                  session.skipRange.outroSeconds + delta,
                ),
              ),
              onCapture: () {
                final seconds = session.captureOutroSeconds();
                if (seconds == null) return;
                _apply(
                  () => session.setOutroSeconds(seconds),
                  seconds > 0
                      ? _tr('已设片尾 {0}', [formatSkipClock(seconds)])
                      : _tr('已关闭跳过片尾'),
                );
              },
              onClear: () =>
                  _apply(() => session.setOutroSeconds(0), _tr('已关闭跳过片尾')),
            ),
            if (desktopMenu) ...[
              divider,
              Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('仅对当前剧集生效'),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  TextButton(
                    style: _menuButtonStyle(AppTheme.playerInk(colors.brightness)),
                    onPressed: range.enabled
                        ? () => _apply(session.clearSkipRange, _tr('已关闭跳过片头片尾'))
                        : null,
                    child: Text(_tr('重置全部')),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _TimelinePreview extends StatelessWidget {
  const _TimelinePreview({
    required this.range,
    required this.position,
    required this.duration,
    required this.introEffective,
    required this.outroTrigger,
    required this.introIgnored,
    required this.outroIgnored,
    required this.cardColor,
    required this.onPreview,
    required this.onChanged,
  });

  final DramaSkipRange range;
  final Duration position;
  final Duration duration;
  final int introEffective;
  final int? outroTrigger;
  final bool introIgnored;
  final bool outroIgnored;
  final Color? cardColor;
  final void Function(int intro, int outro) onPreview;
  final ValueChanged<DramaSkipRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = duration.inSeconds;
    final hasDuration = total > 0;
    final caption = TextStyle(
      fontSize: 11,
      color: colors.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final contentEnd = outroTrigger ?? total;
    final contentLength = hasDuration ? (contentEnd - introEffective) : 0;
    final showMainSpan =
        hasDuration &&
        (introEffective > 0 || outroTrigger != null) &&
        contentLength > 0;
    return Container(
      padding: cardColor == null
          ? const EdgeInsets.fromLTRB(8, 4, 8, 4)
          : const EdgeInsets.fromLTRB(12, 4, 12, 6),
      decoration: ShapeDecoration(
        color: cardColor,
        shape: smoothShape(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          SizedBox(
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 8,
                  height: 12,
                  child: SkipTimelineBar(
                    range: range,
                    position: position,
                    duration: duration,
                    height: 6,
                  ),
                ),
                Positioned.fill(
                  child: _SkipRangeBar(
                    durationSeconds: total,
                    introSeconds: range.introSeconds,
                    outroSeconds: range.outroSeconds,
                    onTarget: (_) {},
                    onPreview: onPreview,
                    onChanged: onChanged,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Text(
                introEffective > 0 ? formatSkipClock(introEffective) : '00:00',
                style: caption.copyWith(
                  color: introEffective > 0
                      ? AppTheme.playerInk(colors.brightness)
                      : colors.onSurfaceVariant,
                  fontWeight: introEffective > 0
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
              Expanded(
                child: Text(
                  !hasDuration
                      ? _tr('等待读取本集时长')
                      : showMainSpan
                      ? _tr('正片 {0}', [formatSkipClock(contentLength)])
                      : formatClock(position),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: caption.copyWith(
                    color: introIgnored || outroIgnored
                        ? colors.error
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                outroTrigger != null
                    ? formatSkipClock(outroTrigger!)
                    : formatClock(duration),
                style: caption.copyWith(
                  color: outroTrigger != null
                      ? colors.tertiary
                      : colors.onSurfaceVariant,
                  fontWeight: outroTrigger != null
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

ButtonStyle _menuButtonStyle(Color color) =>
    TextButton.styleFrom(
      foregroundColor: color,
      disabledForegroundColor: Colors.white38,
      minimumSize: const Size(36, 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shape: smoothShape(8),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      textStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ).copyWith(
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return Colors.white24;
        if (states.contains(WidgetState.hovered)) {
          return Colors.white.withValues(alpha: .14);
        }
        return null;
      }),
    );

class _SkipCard extends StatelessWidget {
  const _SkipCard({
    required this.desktopMenu,
    required this.icon,
    required this.accent,
    required this.title,
    required this.seconds,
    required this.detail,
    required this.warning,
    required this.captureLabel,
    required this.canCapture,
    required this.cardColor,
    required this.onStep,
    required this.onCapture,
    required this.onClear,
  });

  final bool desktopMenu;
  final IconData icon;
  final Color accent;
  final String title;
  final int seconds;
  final String? detail;
  final bool warning;
  final String captureLabel;
  final bool canCapture;
  final Color cardColor;
  final ValueChanged<int> onStep;
  final VoidCallback onCapture;
  final VoidCallback onClear;

  Widget _desktopSection(ColorScheme colors) {
    final active = seconds > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text.rich(
                TextSpan(
                  text: '$title  ',
                  children: [
                    TextSpan(
                      text: active ? formatSkipClock(seconds) : _tr('关闭'),
                      style: TextStyle(
                        color: active ? accent : colors.onSurfaceVariant,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
            TextButton(
              style: _menuButtonStyle(accent),
              onPressed: canCapture ? onCapture : null,
              child: Text(captureLabel),
            ),
          ],
        ),
        Row(
          children: [
            for (final delta in const [-15, -5, 5, 15])
              _RepeatStepButton(
                desktopMenu: true,
                label: '${delta > 0 ? '+' : ''}${delta}s',
                enabled: delta < 0 ? active : seconds < dramaSkipMaxSeconds,
                onStep: () => onStep(delta),
              ),
            Tooltip(
              message: '${_tr('清除')} · $title',
              child: TextButton(
                style: _menuButtonStyle(Colors.white),
                onPressed: active ? onClear : null,
                child: const Icon(Icons.close_rounded, size: 17),
              ),
            ),
          ],
        ),
        if (warning && detail != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
            child: Text(
              detail!,
              style: TextStyle(fontSize: 12, color: colors.error),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (desktopMenu) return _desktopSection(colors);
    final active = seconds > 0;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: ShapeDecoration(
        color: cardColor,
        shape: smoothShape(
          AppRadius.control,
          side: active
              ? BorderSide(color: accent.withValues(alpha: .36))
              : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Row(
                  spacing: 6,
                  children: [
                    Icon(
                      icon,
                      size: 17,
                      color: active ? accent : colors.onSurfaceVariant,
                    ),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? accent.withValues(alpha: .18)
                            : colors.onSurface.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        active ? formatSkipClock(seconds) : _tr('关闭'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: active ? accent : colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _CapturePill(
                label: captureLabel,
                accent: accent,
                onPressed: canCapture ? onCapture : null,
              ),
            ],
          ),
          SizedBox(
            height: 16,
            child: Text(
              detail ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                color: warning ? colors.error : colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: Container(
                  height: 28,
                  decoration: ShapeDecoration(
                    color: colors.onSurface.withValues(alpha: .07),
                    shape: smoothShape(8),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      _RepeatStepButton(
                        label: '-15s',
                        enabled: seconds > 0,
                        onStep: () => onStep(-15),
                      ),
                      _StepDivider(),
                      _RepeatStepButton(
                        label: '-5s',
                        enabled: seconds > 0,
                        onStep: () => onStep(-5),
                      ),
                      _StepDivider(),
                      _RepeatStepButton(
                        label: '+5s',
                        enabled: seconds < dramaSkipMaxSeconds,
                        onStep: () => onStep(5),
                      ),
                      _StepDivider(),
                      _RepeatStepButton(
                        label: '+15s',
                        enabled: seconds < dramaSkipMaxSeconds,
                        onStep: () => onStep(15),
                      ),
                    ],
                  ),
                ),
              ),
              Opacity(
                opacity: active ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !active,
                  child: Tooltip(
                    message: _tr('清除'),
                    child: Material(
                      color: colors.onSurface.withValues(alpha: .08),
                      shape: smoothShape(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: active ? onClear : null,
                        child: const SizedBox(
                          width: 28,
                          height: 28,
                          child: Icon(Icons.close_rounded, size: 16),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResetPill extends StatelessWidget {
  const _ResetPill({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fg = enabled
        ? colors.onSurface
        : colors.onSurface.withValues(alpha: .32);
    return Material(
      color: colors.onSurface.withValues(alpha: enabled ? .10 : .05),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(Icons.restart_alt_rounded, size: 14, color: fg),
              Text(
                _tr('重置全部'),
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

class _CapturePill extends StatelessWidget {
  const _CapturePill({
    required this.label,
    required this.accent,
    required this.onPressed,
  });

  final String label;
  final Color accent;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Material(
      color: enabled
          ? accent.withValues(alpha: .2)
          : colors.onSurface.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(
                Icons.my_location_rounded,
                size: 13,
                color: enabled
                    ? accent
                    : colors.onSurfaceVariant.withValues(alpha: .5),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: enabled
                      ? accent
                      : colors.onSurfaceVariant.withValues(alpha: .5),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 14,
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .1),
  );
}

class _RepeatStepButton extends StatefulWidget {
  const _RepeatStepButton({
    required this.label,
    required this.enabled,
    required this.onStep,
    this.desktopMenu = false,
  });

  final bool desktopMenu;
  final String label;
  final bool enabled;
  final VoidCallback onStep;

  @override
  State<_RepeatStepButton> createState() => _RepeatStepButtonState();
}

class _RepeatStepButtonState extends State<_RepeatStepButton> {
  Timer? _timer;

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _fire() {
    if (!widget.enabled) {
      _stop();
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    widget.onStep();
  }

  void _startRepeat() {
    if (!widget.enabled) return;
    _stop();
    _fire();
    _timer = Timer.periodic(const Duration(milliseconds: 180), (_) => _fire());
  }

  @override
  void didUpdateWidget(_RepeatStepButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: widget.enabled ? (_) => _startRepeat() : null,
        onLongPressEnd: (_) => _stop(),
        onLongPressCancel: _stop,
        child: widget.desktopMenu
            ? TextButton(
                style: _menuButtonStyle(Colors.white).copyWith(
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                ),
                onPressed: widget.enabled ? _fire : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(widget.label),
                ),
              )
            : InkWell(
                onTap: widget.enabled ? _fire : null,
                child: Center(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: widget.enabled
                          ? colors.onSurface
                          : colors.onSurfaceVariant.withValues(alpha: .38),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

enum _SkipHandle { intro, outro }

class _SkipRangeBar extends StatefulWidget {
  const _SkipRangeBar({
    required this.durationSeconds,
    required this.introSeconds,
    required this.outroSeconds,
    required this.onTarget,
    required this.onPreview,
    required this.onChanged,
  });

  final int durationSeconds;
  final int introSeconds;
  final int outroSeconds;
  final ValueChanged<_SkipHandle> onTarget;
  final void Function(int intro, int outro) onPreview;
  final ValueChanged<DramaSkipRange> onChanged;

  @override
  State<_SkipRangeBar> createState() => _SkipRangeBarState();
}

class _SkipRangeBarState extends State<_SkipRangeBar> {
  _SkipHandle? _active;
  int _dragIntro = 0;
  int _dragOutro = 0;
  double _width = 0;

  int get _maxSum =>
      widget.durationSeconds -
      dramaSkipIntroTailGuardSeconds -
      dramaSkipMinContentSeconds;

  void _begin(Offset local, double width) {
    _width = width;
    if (width <= 0 || _maxSum < 0) return;
    final duration = widget.durationSeconds;
    final introX = widget.introSeconds / duration * width;
    final outroX = (duration - widget.outroSeconds) / duration * width;
    final handle = (local.dx - introX).abs() <= (local.dx - outroX).abs()
        ? _SkipHandle.intro
        : _SkipHandle.outro;
    _active = handle;
    _dragIntro = widget.introSeconds;
    _dragOutro = widget.outroSeconds;
    widget.onTarget(handle);
    _move(local);
  }

  void _move(Offset local) {
    final active = _active;
    final duration = widget.durationSeconds;
    final width = _width;
    if (active == null || width <= 0 || duration <= 0 || _maxSum < 0) return;
    final sec = (local.dx / width * duration).round().clamp(0, duration);
    int nextIntro;
    int nextOutro;
    if (active == _SkipHandle.intro) {
      final maxIntro = (_maxSum - _dragOutro).clamp(0, duration);
      nextIntro = sec.clamp(0, maxIntro);
      nextOutro = _dragOutro;
    } else {
      final maxOutro = (_maxSum - _dragIntro).clamp(0, duration);
      nextIntro = _dragIntro;
      nextOutro = (duration - sec).clamp(0, maxOutro);
    }
    if (nextIntro == _dragIntro && nextOutro == _dragOutro) return;
    setState(() {
      _dragIntro = nextIntro;
      _dragOutro = nextOutro;
    });
    widget.onPreview(_dragIntro, _dragOutro);
  }

  void _commit() {
    final active = _active;
    if (active == null) return;
    setState(() => _active = null);
    widget.onChanged(
      DramaSkipRange(introSeconds: _dragIntro, outroSeconds: _dragOutro),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = widget.durationSeconds;
    final enabled = duration > 0 && _maxSum > 0;
    final intro =
        _active == _SkipHandle.intro ? _dragIntro : widget.introSeconds;
    final outro =
        _active == _SkipHandle.outro ? _dragOutro : widget.outroSeconds;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final introX = enabled
            ? (intro / duration).clamp(0.0, 1.0) * width
            : 0.0;
        final outroX = enabled
            ? ((duration - outro) / duration).clamp(0.0, 1.0) * width
            : width;
        final introActive = _active == _SkipHandle.intro;
        final outroActive = _active == _SkipHandle.outro;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: enabled
              ? (event) => _begin(event.localPosition, width)
              : null,
          onPointerMove: enabled ? (event) => _move(event.localPosition) : null,
          onPointerUp: enabled ? (_) => _commit() : null,
          onPointerCancel: enabled ? (_) => _commit() : null,
          child: SizedBox.expand(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (enabled) ...[
                  _connector(
                    introX,
                    AppTheme.playerInk(colors.brightness),
                    active: introActive,
                  ),
                  _connector(
                    outroX,
                    colors.tertiary,
                    active: outroActive,
                  ),
                  _thumb(
                    x: introX,
                    color: AppTheme.playerInk(colors.brightness),
                    active: introActive,
                  ),
                  _thumb(
                    x: outroX,
                    color: colors.tertiary,
                    active: outroActive,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// 从细条底部连到拇指顶部的 2px 指针线，拇指放在条下方不遮挡轨道。
  Widget _connector(double x, Color color, {required bool active}) =>
      Positioned(
        left: x - 1,
        top: 17,
        width: 2,
        height: active ? 4 : 6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: .9),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      );

  Widget _thumb({
    required double x,
    required Color color,
    required bool active,
  }) {
    final size = active ? 20.0 : 16.0;
    final top = active ? 21.0 : 23.0;
    return Positioned(
      left: x - size / 2,
      top: top,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: active ? 4 : 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x73000000),
              blurRadius: 6,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}
