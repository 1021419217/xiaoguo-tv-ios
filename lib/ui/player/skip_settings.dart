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

class SkipSettingsPanel extends StatefulWidget {
  const SkipSettingsPanel({
    super.key,
    required this.session,
    required this.onFailure,
  });

  final PlaybackSession session;
  final VoidCallback onFailure;

  @override
  State<SkipSettingsPanel> createState() => _SkipSettingsPanelState();
}

class _SkipSettingsPanelState extends State<SkipSettingsPanel> {
  _SkipHandle _target = _SkipHandle.intro;
  int? _previewIntro;
  int? _previewOutro;

  PlaybackSession get session => widget.session;

  Future<void> _apply(Future<void> Function() change) async {
    try {
      await change();
    } catch (_) {
      widget.onFailure();
    }
  }

  void _step(int delta) {
    final range = session.skipRange;
    final intro = _previewIntro ?? range.introSeconds;
    final outro = _previewOutro ?? range.outroSeconds;
    if (_target == _SkipHandle.intro) {
      _apply(() => session.setIntroSeconds(intro + delta));
    } else {
      _apply(() => session.setOutroSeconds(outro + delta));
    }
  }

  void _capture() {
    if (_target == _SkipHandle.intro) {
      _apply(() => session.setIntroSeconds(session.captureIntroSeconds()));
    } else {
      final captured = session.captureOutroSeconds();
      if (captured != null) {
        _apply(() => session.setOutroSeconds(captured));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final range = session.skipRange;
      final intro = _previewIntro ?? range.introSeconds;
      final outro = _previewOutro ?? range.outroSeconds;
      final durationSec = session.player.state.duration.inSeconds;
      final introIgnored = range.introSeconds > 0 &&
          effectiveIntroSeconds(
                introSeconds: range.introSeconds,
                durationSeconds: durationSec,
              ) <=
              0;
      final outroTrigger = outroTriggerSeconds(
        introSeconds: range.introSeconds,
        outroSeconds: range.outroSeconds,
        durationSeconds: durationSec,
      );
      final outroIgnored = range.outroSeconds > 0 && outroTrigger == null;
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 6,
              children: [
                Icon(Icons.double_arrow_rounded, size: 17, color: colors.primary),
                Text('拖动选择区间', style: theme.textTheme.titleSmall),
                const Spacer(),
                Text(
                  durationSec > 0 ? formatSkipClock(durationSec) : '等待加载',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            _SkipRangeBar(
              durationSeconds: durationSec,
              introSeconds: range.introSeconds,
              outroSeconds: range.outroSeconds,
              onTarget: (handle) => setState(() => _target = handle),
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
            Text(
              '片头 ${formatSkipClock(intro)}　·　片尾 ${formatSkipClock(outro)}',
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                color: colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Row(
              spacing: 6,
              children: [
                _MiniTab(
                  label: '片头',
                  selected: _target == _SkipHandle.intro,
                  onSelected: () => setState(() => _target = _SkipHandle.intro),
                ),
                _MiniTab(
                  label: '片尾',
                  selected: _target == _SkipHandle.outro,
                  onSelected: () => setState(() => _target = _SkipHandle.outro),
                ),
                const SizedBox(width: 6),
                _MiniButton(
                  label: '−1秒',
                  enabled: intro > 0 || outro > 0,
                  onPressed: () => _step(-1),
                ),
                _MiniButton(
                  label: '+1秒',
                  enabled: (_target == _SkipHandle.intro
                          ? intro
                          : outro) <
                      dramaSkipMaxSeconds,
                  onPressed: () => _step(1),
                ),
                const Spacer(),
                _MiniButton(
                  label: '设为当前',
                  enabled: session.ready,
                  onPressed: _capture,
                ),
              ],
            ),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Text(
                    introIgnored
                        ? '本集较短，片头跳过暂不生效'
                        : outroIgnored
                        ? '剩余正片不足，片尾跳过暂不生效'
                        : '按剧保存，仅对当前剧集生效',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: introIgnored || outroIgnored
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (range.enabled)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _apply(session.clearSkipRange),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '重置',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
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

  int get _maxSum => widget.durationSeconds -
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
    _active = null;
    widget.onChanged(DramaSkipRange(
      introSeconds: _dragIntro,
      outroSeconds: _dragOutro,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = widget.durationSeconds;
    final enabled = duration > 0 && _maxSum > 0;
    final intro = _active == _SkipHandle.intro ? _dragIntro : widget.introSeconds;
    final outro = _active == _SkipHandle.outro ? _dragOutro : widget.outroSeconds;
    final introFrac = enabled ? (intro / duration).clamp(0.0, 1.0) : 0.0;
    final outroStartFrac = enabled
        ? ((duration - outro) / duration).clamp(0.0, 1.0)
        : 1.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: enabled
              ? (event) => _begin(event.localPosition, width)
              : null,
          onPointerMove: enabled ? (event) => _move(event.localPosition) : null,
          onPointerUp: enabled ? (_) => _commit() : null,
          onPointerCancel: enabled ? (_) => _commit() : null,
          child: SizedBox(
            height: 40,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: Center(
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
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
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(4),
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
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(4),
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
    );
  }

  Widget _handle(double x, ColorScheme colors) => Positioned(
    left: x - 7,
    child: Container(
      width: 14,
      height: 26,
      decoration: BoxDecoration(
        color: colors.primary,
        border: Border.all(color: colors.surface, width: 2),
        borderRadius: BorderRadius.circular(7),
      ),
    ),
  );
}

class _MiniTab extends StatelessWidget {
  const _MiniTab({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onSelected,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? colors.primary.withValues(alpha: .18)
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.primary : colors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? onPressed : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: enabled
                ? colors.onSurface
                : colors.onSurfaceVariant.withValues(alpha: .5),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
