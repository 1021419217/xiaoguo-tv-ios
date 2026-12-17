import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../../app_device.dart';
import '../../download_export.dart';
import '../../playback_preferences.dart';
import '../../playback_session.dart';
import '../theme/app_theme.dart';
import 'cast_page.dart';
import 'danmaku_settings.dart';
import 'playback_speed_slider.dart';

(Color, ThemeData)? _darkPlayerTheme;

ThemeData playerTheme(BuildContext context) {
  final theme = Theme.of(context);
  if (theme.brightness == Brightness.dark) return theme;
  final seed = theme.colorScheme.primary;
  if (_darkPlayerTheme case (final cached, final dark) when cached == seed) {
    return dark;
  }
  final dark = AppTheme.build(seed, Brightness.dark, television: false);
  _darkPlayerTheme = (seed, dark);
  return dark;
}

Future<void> showPlayerSheet(
  BuildContext context,
  WidgetBuilder builder, {
  bool dark = true,
}) {
  final theme = dark ? playerTheme(context) : Theme.of(context);
  final height = MediaQuery.sizeOf(context).height * .6;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: theme.colorScheme.surfaceContainerLow,
    constraints: BoxConstraints.tightFor(height: height),
    builder: (context) => Theme(
      data: theme,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: theme.colorScheme.onSurface),
        child: Builder(builder: builder),
      ),
    ),
  );
}

class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
      child: Row(spacing: 8, children: children),
    ),
  );
}

const sheetTitle = TextStyle(fontSize: 20, fontWeight: FontWeight.w700);

class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({
    super.key,
    required this.session,
    required this.onFailure,
    this.onMiniWindow,
  });
  final PlaybackSession session;
  final VoidCallback onFailure;
  final VoidCallback? onMiniWindow;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(
        children: [
          const Expanded(child: Text('播放设置', style: sheetTitle)),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
            tooltip: '关闭',
          ),
        ],
      ),
      Expanded(
        child: PlaybackSettingsList(
          session: session,
          onFailure: onFailure,
          onMiniWindow: onMiniWindow,
          onCast: () {
            final navigator = Navigator.of(context);
            navigator.pop();
            unawaited(startCast(navigator.context, session));
          },
        ),
      ),
    ],
  );
}

class PlaybackSettingsList extends StatelessWidget {
  const PlaybackSettingsList({
    super.key,
    required this.session,
    required this.onFailure,
    this.onMiniWindow,
    required this.onCast,
  });
  final PlaybackSession session;
  final VoidCallback onFailure;
  final VoidCallback? onMiniWindow;
  final VoidCallback onCast;

  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
    } catch (_) {
      onFailure();
    }
  }

  /// 本地已下载视频的保存/分享：先取真实 mp4 路径，再走原生。
  /// 只在 iOS 上提供这两个入口（Android 走下载页的导出/文件 App）。
  /// 成功/失败由 [_LocalActionTile] 就地反馈，不依赖会被面板挡住的 SnackBar。
  Future<void> _localAction(bool save) async {
    final source = await localExportPath(
      session.repository,
      session.detail.drama,
      session.episode,
    );
    if (save) {
      await AppDevice.saveVideoToPhotos(source);
    } else {
      await AppDevice.openVideoWith(source);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final label = TextStyle(fontSize: 14, color: colors.onSurfaceVariant);
      final qualityChoices = session.local
          ? [
              _Choice(
                label: session.qualityLabel,
                selected: true,
                onSelected: null,
              ),
            ]
          : [
              for (final quality in {...session.qualities, 0})
                _Choice(
                  label: quality == 0 ? '自动' : '${quality}P',
                  selected: quality == session.quality,
                  onSelected: session.ready
                      ? () => _change(() => session.setQuality(quality))
                      : null,
                ),
            ];
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          PlaybackSpeedSlider(
            title: '倍速',
            speed: session.speed,
            onCommit: (speed) => _change(() => session.setSpeed(speed)),
          ),
          const SizedBox(height: 10),
          _PlaybackGroup(
            icon: Icons.high_quality_outlined,
            title: '清晰度',
            choices: qualityChoices,
          ),
          _PlaybackGroup(
            icon: Icons.aspect_ratio_rounded,
            title: '画面比例',
            choices: [
              for (final fit in VideoFit.values)
                _Choice(
                  label: fit.label,
                  selected: fit == session.videoFit,
                  onSelected: () => _change(() => session.setVideoFit(fit)),
                ),
            ],
          ),
          _PlaybackGroup(
            icon: Icons.bedtime_outlined,
            title: sleepTimerLabel(session),
            choices: [
              for (final choice in sleepChoices)
                _Choice(
                  label: choice.label,
                  selected: choice.selected(session),
                  onSelected: () => choice.apply(session),
                ),
            ],
          ),
          if (session.danmakuSupported) ...[
            const Divider(height: 1),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('弹幕'),
              value: session.danmakuEnabled,
              onChanged: (_) => _change(session.toggleDanmaku),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(Icons.text_fields_rounded),
              title: const Text('弹幕样式'),
              subtitle: Text(
                '字号、颜色、透明度与显示区域',
                style: TextStyle(fontSize: 12, color: label.color),
              ),
              children: [
                DanmakuSettings(
                  session: session,
                  onFailure: onFailure,
                  dense: true,
                ),
              ],
            ),
          ],
          if (onMiniWindow case final onMiniWindow?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.picture_in_picture_alt_rounded),
              title: const Text('小窗播放'),
              onTap: onMiniWindow,
            ),
          if (castSupported)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cast_rounded),
              title: const Text('投屏'),
              onTap: onCast,
            ),
          // 仅本地已下载视频、且 iOS 上提供（原生已实现相册保存与系统分享）。
          if (session.local && Platform.isIOS) ...[
            const Divider(height: 1),
            _LocalActionTile(
              icon: Icons.photo_library_outlined,
              title: '保存到相册',
              subtitle: '存到系统相册',
              successText: '已保存到相册',
              action: () => _localAction(true),
            ),
            _LocalActionTile(
              icon: Icons.ios_share_rounded,
              title: '用其他应用打开',
              subtitle: '存到文件或分享给其他 App',
              successText: '已打开分享面板',
              action: () => _localAction(false),
            ),
          ],
        ],
      );
    },
  );
}

typedef SleepChoice = ({
  String label,
  bool Function(PlaybackSession) selected,
  void Function(PlaybackSession) apply,
});

final List<SleepChoice> sleepChoices = [
  (
    label: '关闭',
    selected: (session) =>
        session.sleepMinutes == 0 && !session.sleepAtEpisodeEnd,
    apply: (session) => session.setSleepTimer(),
  ),
  (
    label: '播完本集',
    selected: (session) => session.sleepAtEpisodeEnd,
    apply: (session) => session.setSleepTimer(episodeEnd: true),
  ),
  for (final minutes in const [15, 30, 60, 90])
    (
      label: '$minutes 分钟',
      selected: (session) => session.sleepMinutes == minutes,
      apply: (session) => session.setSleepTimer(minutes: minutes),
    ),
];

String sleepTimerLabel(PlaybackSession session) {
  if (session.sleepAtEpisodeEnd) return '定时停止 · 本集播完后暂停';
  final at = session.sleepAt;
  if (at == null) return '定时停止';
  final time =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  return '定时停止 · $time 暂停';
}

class _PlaybackGroup extends StatelessWidget {
  const _PlaybackGroup({
    required this.icon,
    required this.title,
    required this.choices,
  });

  final IconData icon;
  final String title;
  final List<_Choice> choices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, size: 19, color: colors.primary),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.titleSmall),
                ),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 8.0;
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final minimum = 64.0 * scale;
              final capacity = ((box.maxWidth + gap) / (minimum + gap))
                  .floor()
                  .clamp(1, 4);
              final rows = (choices.length / capacity).ceil();
              final columns = (choices.length / rows).ceil();
              final width = (box.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final choice in choices)
                    SizedBox(width: width, child: choice),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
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
    final foreground = selected ? colors.onPrimary : colors.onSurface;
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
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            alignment: Alignment.center,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: onSelected == null && !selected
                    ? colors.onSurfaceVariant
                    : foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 本地保存/分享操作行：把反馈做在按钮自身。
/// 点击立刻进入「进行中」并禁用，避免用户以为没点到而重复点击；
/// 成功显示对勾与成功文案，失败显示原因，2 秒后自动复位。
enum _LocalActionPhase { idle, running, success, failure }

class _LocalActionTile extends StatefulWidget {
  const _LocalActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.successText,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String successText;
  final Future<void> Function() action;

  @override
  State<_LocalActionTile> createState() => _LocalActionTileState();
}

class _LocalActionTileState extends State<_LocalActionTile> {
  _LocalActionPhase _phase = _LocalActionPhase.idle;
  String _message = '';

  Future<void> _run() async {
    if (_phase == _LocalActionPhase.running) return;
    setState(() {
      _phase = _LocalActionPhase.running;
      _message = '';
    });
    try {
      await widget.action();
      if (!mounted) return;
      setState(() {
        _phase = _LocalActionPhase.success;
        _message = widget.successText;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _LocalActionPhase.failure;
        _message = '$error';
      });
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() {
      _phase = _LocalActionPhase.idle;
      _message = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final running = _phase == _LocalActionPhase.running;
    final success = _phase == _LocalActionPhase.success;
    final failure = _phase == _LocalActionPhase.failure;
    final IconData leading = success
        ? Icons.check_circle_rounded
        : failure
        ? Icons.error_outline_rounded
        : widget.icon;
    final Color iconColor = success
        ? colors.primary
        : failure
        ? colors.error
        : colors.primary;
    final String label = running ? '正在处理…' : (success || failure ? _message : widget.title);
    final Color labelColor = failure ? colors.error : colors.onSurface;
    return Material(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: running ? null : _run,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: running
                    ? CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: colors.primary,
                      )
                    : Icon(leading, color: iconColor),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Text(
                        label,
                        key: ValueKey(label),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: labelColor,
                        ),
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
