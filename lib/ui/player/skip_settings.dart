import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

const _skipChoices = [0, 5, 10, 15, 20, 30, 45, 60];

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
          spacing: 14,
          children: [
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
              onSelect: (seconds) =>
                  _apply(() => session.setIntroSeconds(seconds)),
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
              onSelect: (seconds) =>
                  _apply(() => session.setOutroSeconds(seconds)),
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

class _SkipSection extends StatelessWidget {
  const _SkipSection({
    required this.icon,
    required this.title,
    required this.seconds,
    required this.caption,
    required this.warning,
    required this.captureLabel,
    required this.canCapture,
    required this.onSelect,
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
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onStep;
  final VoidCallback onCapture;

  Future<void> _askCustomSeconds(BuildContext context) async {
    final controller = TextEditingController(
      text: seconds > 0 ? '$seconds' : '',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$title · 自定义秒数'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: '秒数',
            suffixText: '秒',
            helperText: '可输入 0～$dramaSkipMaxSeconds 的任意整数',
          ),
          onSubmitted: (_) => Navigator.pop(dialogContext, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final parsed = int.tryParse(controller.text.trim());
    controller.dispose();
    if (confirmed != true || parsed == null) return;
    onSelect(parsed.clamp(0, dramaSkipMaxSeconds));
  }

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
            _SmallButton(
              label: '−5秒',
              onPressed: seconds > 0 ? () => onStep(-5) : null,
            ),
            _SmallButton(
              label: '+5秒',
              onPressed: seconds < dramaSkipMaxSeconds
                  ? () => onStep(5)
                  : null,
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
            for (final choice in _skipChoices)
              _SkipChoice(
                label: choice == 0 ? '关闭' : '$choice秒',
                selected: seconds == choice,
                onSelected: () => onSelect(choice),
              ),
            _SkipChoice(
              label: '自定义',
              selected: false,
              onSelected: () => _askCustomSeconds(context),
            ),
            _SkipChoice(
              label: captureLabel,
              selected: false,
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
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      enabled: onSelected != null,
      child: Material(
        color: selected ? colors.primary : colors.surfaceContainerHighest,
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
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? colors.onPrimary : colors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 28),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        foregroundColor: colors.primary,
      ),
      child: Text(label),
    );
  }
}
