import 'package:flutter/material.dart';

import '../../playback_preferences.dart';
import '../theme/app_theme.dart';

/// 倍速滑杆：0.5x～3.0x，步进 0.05x，松开时提交。
/// 移植自上游播放设置面板；拖动过程只更新本地预览，避免每帧写盘。
class PlaybackSpeedSlider extends StatefulWidget {
  const PlaybackSpeedSlider({
    super.key,
    required this.title,
    required this.speed,
    required this.onCommit,
  });

  final String title;
  final double speed;
  final Future<void> Function(double) onCommit;

  @override
  State<PlaybackSpeedSlider> createState() => _PlaybackSpeedSliderState();
}

class _PlaybackSpeedSliderState extends State<PlaybackSpeedSlider> {
  double? _preview;
  int _revision = 0;

  void _show(double value) {
    _revision++;
    setState(() => _preview = snapPlaybackSpeed(value));
  }

  Future<void> _commit(double value) async {
    _show(value);
    final revision = _revision;
    try {
      await widget.onCommit(_preview!);
    } finally {
      if (mounted && revision == _revision) setState(() => _preview = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final speed = _preview ?? widget.speed;
    return Column(
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(Icons.speed_rounded, size: 19, color: AppTheme.playerInk(colors.brightness)),
            Expanded(
              child: Text(widget.title, style: theme.textTheme.titleSmall),
            ),
            Text(
              '$speed×',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppTheme.playerInk(colors.brightness),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            IconButton(
              tooltip: '恢复原速',
              onPressed: speed == 1 ? null : () => _commit(1),
              icon: const Icon(Icons.restart_alt_rounded, size: 20),
            ),
          ],
        ),
        Row(
          children: [
            Text('${minPlaybackSpeed}x', style: theme.textTheme.bodySmall),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  tickMarkShape: SliderTickMarkShape.noTickMark,
                  trackHeight: 5,
                  inactiveTrackColor: colors.outlineVariant,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                  ),
                ),
                child: Semantics(
                  label: widget.title,
                  child: Slider(
                    key: const ValueKey('playback-speed-slider'),
                    min: minPlaybackSpeed,
                    max: maxPlaybackSpeed,
                    divisions:
                        ((maxPlaybackSpeed - minPlaybackSpeed) *
                                playbackStepsPerUnit)
                            .round(),
                    value: speed.clamp(minPlaybackSpeed, maxPlaybackSpeed).toDouble(),
                    semanticFormatterCallback: (value) =>
                        '${snapPlaybackSpeed(value)} 倍速',
                    onChanged: _show,
                    onChangeEnd: _commit,
                  ),
                ),
              ),
            ),
            Text('${maxPlaybackSpeed}x', style: theme.textTheme.bodySmall),
          ],
        ),
      ],
    );
  }
}
