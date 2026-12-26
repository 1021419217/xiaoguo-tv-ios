import 'package:flutter/material.dart';

import '../../drama_skip_range.dart';
import '../../playback_session.dart';

String skipRangeSummary(DramaSkipRange range) {
  if (range.isEmpty) return '未设置';
  if (range.introSeconds > 0 && range.outroSeconds > 0) {
    return '片头 ${formatSkipClock(range.introSeconds)} · 片尾 ${formatSkipClock(range.outroSeconds)}';
  }
  if (range.introSeconds > 0) {
    return '片头 ${formatSkipClock(range.introSeconds)}';
  }
  return '片尾 ${formatSkipClock(range.outroSeconds)}';
}

class SkipSettingsPanel extends StatelessWidget {
  const SkipSettingsPanel({
    super.key,
    required this.session,
    required this.onFailure,
  });

  final PlaybackSession session;
  final VoidCallback onFailure;

  Future<void> _apply(Future<void> Function() change) async {
    try {
      await change();
    } catch (_) {
      onFailure();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final range = session.skipRange;
      final durationSec = session.player.state.duration.inSeconds;
      final introEffective = effectiveIntroSeconds(
        introSeconds: range.introSeconds,
        durationSeconds: durationSec,
      );
      final outroTrigger = outroTriggerSeconds(
        introSeconds: range.introSeconds,
        outroSeconds: range.outroSeconds,
        durationSeconds: durationSec,
      );
      final introIgnored = range.introSeconds > 0 && introEffective <= 0;
      final outroIgnored = range.outroSeconds > 0 && outroTrigger == null;
      final currentIntro = session.captureIntroSeconds();
      final currentOutro = session.captureOutroSeconds();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            _SkipRangeBar(
              durationSeconds: durationSec,
              introSeconds: range.introSeconds,
              outroSeconds: range.outroSeconds,
              onChanged: (next) => _apply(() => session.setSkipRange(next)),
            ),
            _SkipSection(
              icon: Icons.first_page_rounded,
              title: '跳过片头',
              seconds: range.introSeconds,
              caption: introIgnored
                  ? '当前集较短，片头跳过暂不生效'
                  : range.introSeconds > 0
                  ? '本剧每集从 ${formatSkipClock(range.introSeconds)} 开始播放'
                  : '每集从头播放',
              warning: introIgnored,
              captureLabel: session.ready
                  ? '设为当前 ${formatSkipClock(currentIntro)}'
                  : '设为当前',
              canCapture: session.ready,
              onStep: (delta) => _apply(
                () => session.setIntroSeconds(range.introSeconds + delta),
              ),
              onCapture: () => _apply(
                () => session.setIntroSeconds(session.captureIntroSeconds()),
              ),
            ),
            _SkipSection(
              icon: Icons.last_page_rounded,
              title: '跳过片尾',
              seconds: range.outroSeconds,
              caption: outroIgnored
                  ? '剩余正片不足，片尾跳过暂不生效'
                  : outroTrigger != null
                  ? '播至 ${formatSkipClock(outroTrigger)} 自动下一集'
                  : '按距结尾时长计算',
              warning: outroIgnored,
              captureLabel: session.ready && currentOutro != null
                  ? '设为当前 ${formatSkipClock(currentOutro)}'
                  : '设为当前',
              canCapture: session.ready && currentOutro != null,
              onStep: (delta) => _apply(
                () => session.setOutroSeconds(range.outroSeconds + delta),
              ),
              onCapture: () {
                final captured = session.captureOutroSeconds();
                if (captured != null) {
                  _apply(() => session.setOutroSeconds(captured));
                }
              },
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '按剧保存，仅对当前剧集生效',
                    style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: range.enabled
                      ? () => _apply(session.clearSkipRange)
                      : null,
                  child: const Text('重置全部'),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

enum _SkipHandle { intro, outro }

class _SkipRangeBar extends StatefulWidget {
  const _SkipRangeBar({
    required this.durationSeconds,
    required this.introSeconds,
    required this.outroSeconds,
    required this.onChanged,
  });

  final int durationSeconds;
  final int introSeconds;
  final int outroSeconds;
  final ValueChanged<DramaSkipRange> onChanged;

  @override
  State<_SkipRangeBar> createState() => _SkipRangeBarState();
}

class _SkipRangeBarState extends State<_SkipRangeBar> {
  _SkipHandle? _active;
  int _dragIntro = 0;
  int _dragOutro = 0;

  int get _maxSum => widget.durationSeconds -
      dramaSkipIntroTailGuardSeconds -
      dramaSkipMinContentSeconds;

  void _begin(Offset local, double width) {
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
    _move(local, width);
  }

  void _move(Offset local, double width) {
    final active = _active;
    final duration = widget.durationSeconds;
    if (active == null || width <= 0 || duration <= 0 || _maxSum < 0) return;
    final sec = (local.dx / width * duration).round().clamp(0, duration);
    setState(() {
      if (active == _SkipHandle.intro) {
        final maxIntro = (_maxSum - _dragOutro).clamp(0, duration);
        _dragIntro = sec.clamp(0, maxIntro);
      } else {
        final maxOutro = (_maxSum - _dragIntro).clamp(0, duration);
        _dragOutro = (duration - sec).clamp(0, maxOutro);
      }
    });
  }

  void _commit() {
    final active = _active;
    if (active == null) return;
    _active = null;
    widget.onChanged(DramaSkipRange(
      introSeconds: _dragIntro,
      outroSeconds: _dragOutro,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = widget.durationSeconds;
    final enabled = duration > 0 && _maxSum > 0;
    final intro = _active == _SkipHandle.intro ? _dragIntro : widget.introSeconds;
    final outro = _active == _SkipHandle.outro ? _dragOutro : widget.outroSeconds;
    final introFrac = enabled ? (intro / duration).clamp(0.0, 1.0) : 0.0;
    final outroStartFrac = enabled
        ? ((duration - outro) / duration).clamp(0.0, 1.0)
        : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Icon(Icons.tune_rounded, size: 17, color: colors.primary),
            const SizedBox(width: 6),
            Text('拖动选择区间', style: theme.textTheme.titleSmall),
            const Spacer(),
            Text(
              enabled ? formatSkipClock(duration) : '等待加载',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled ? (d) => _begin(d.localPosition, width) : null,
              onTapUp: enabled ? (_) => _commit() : null,
              onPanStart: enabled ? (d) => _begin(d.localPosition, width) : null,
              onPanUpdate: enabled ? (d) => _move(d.localPosition, width) : null,
              onPanEnd: enabled ? (_) => _commit() : null,
              onPanCancel: enabled ? _commit : null,
              child: SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Positioned.fill(
                      child: Center(
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                    ),
                    if (introFrac > 0)
                      Positioned(
                        left: 0,
                        width: introFrac * width,
                        child: Center(
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ),
                    if (outroStartFrac < 1)
                      Positioned(
                        left: outroStartFrac * width,
                        width: (1 - outroStartFrac) * width,
                        child: Center(
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ),
                    if (enabled) ...[
                      _handle(introFrac * width, colors),
                      _handle(outroStartFrac * width, colors),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        Text(
          enabled
              ? '片头 ${formatSkipClock(intro)} · 拖左柄　｜　片尾 ${formatSkipClock(outro)} · 拖右柄'
              : '开始播放后可直接在进度条上拖选片头片尾',
          style: TextStyle(
            fontSize: 12,
            color: colors.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _handle(double x, ColorScheme colors) => Positioned(
    left: x - 6,
    child: Container(
      width: 12,
      height: 28,
      decoration: BoxDecoration(
        color: colors.primary,
        border: Border.all(color: colors.surface, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
    ),
  );
}

class _SkipSection extends StatelessWidget {
  const _SkipSection({
    required this.icon,
    required this.title,
    required this.seconds,
    required this.caption,
    required this.warning,
    required this.captureLabel,
    required this.canCapture,
    required this.onStep,
    required this.onCapture,
  });

  final IconData icon;
  final String title;
  final int seconds;
  final String caption;
  final bool warning;
  final String captureLabel;
  final bool canCapture;
  final ValueChanged<int> onStep;
  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(icon, size: 19, color: colors.primary),
            Expanded(
              child: Text(title, style: theme.textTheme.titleSmall),
            ),
            Text(
              formatSkipClock(seconds),
              style: theme.textTheme.labelLarge?.copyWith(
                color: warning ? colors.error : colors.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Text(
          caption,
          style: TextStyle(
            fontSize: 12,
            color: warning ? colors.error : colors.onSurfaceVariant,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SkipChoice(
              label: '−1秒',
              onSelected: seconds > 0 ? () => onStep(-1) : null,
            ),
            _SkipChoice(
              label: '+1秒',
              onSelected: seconds < dramaSkipMaxSeconds
                  ? () => onStep(1)
                  : null,
            ),
            _SkipChoice(
              label: captureLabel,
              onSelected: canCapture ? onCapture : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _SkipChoice extends StatelessWidget {
  const _SkipChoice({
    required this.label,
    required this.onSelected,
  });

  final String label;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      enabled: onSelected != null,
      child: Material(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        animationDuration: Duration.zero,
        child: InkWell(
          onTap: onSelected,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            alignment: Alignment.center,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
