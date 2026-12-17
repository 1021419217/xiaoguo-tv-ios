import 'package:flutter/material.dart';

import '../../app_device.dart';
import '../../core_bridge.dart';
import '../../download_export.dart';
import '../../models.dart';

/// 从下载列表直接把某一集保存到相册 / 用其他应用打开，无需先进入播放页。
/// 只在 iOS 上调用（原生仅 iOS 实现了相册保存与系统分享）。
Future<void> showLocalExportSheet(
  BuildContext context, {
  required AppRepository repository,
  required Drama drama,
  required List<DownloadJob> episodes,
}) async {
  final colors = Theme.of(context).colorScheme;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: colors.surfaceContainerLow,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .72,
    ),
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '保存到本地',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        drama.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: '关闭',
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              itemCount: episodes.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) => _EpisodeExportTile(
                job: episodes[index],
                repository: repository,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EpisodeExportTile extends StatelessWidget {
  const _EpisodeExportTile({required this.job, required this.repository});

  final DownloadJob job;
  final AppRepository repository;

  /// 纯操作：成功/失败由 [_ActionButton] 就地反馈，不依赖会被面板挡住的 SnackBar。
  Future<void> _act(bool save) async {
    final source = await localExportPath(repository, job.drama, job.episode);
    if (save) {
      await AppDevice.saveVideoToPhotos(source);
    } else {
      await AppDevice.openVideoWith(source);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '第 ${job.episode.number} 集',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    job.episode.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _ActionButton(
              icon: Icons.photo_library_outlined,
              label: '相册',
              successText: '已存相册',
              action: () => _act(true),
            ),
            const SizedBox(width: 6),
            _ActionButton(
              icon: Icons.ios_share_rounded,
              label: '分享',
              successText: '已打开',
              action: () => _act(false),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ActionPhase { idle, running, success, failure }

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.successText,
    required this.action,
  });

  final IconData icon;
  final String label;
  final String successText;
  final Future<void> Function() action;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  _ActionPhase _phase = _ActionPhase.idle;
  String _message = '';

  Future<void> _run() async {
    if (_phase == _ActionPhase.running) return;
    setState(() {
      _phase = _ActionPhase.running;
      _message = '';
    });
    try {
      await widget.action();
      if (!mounted) return;
      setState(() {
        _phase = _ActionPhase.success;
        _message = widget.successText;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _ActionPhase.failure;
        _message = '$error';
      });
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() {
      _phase = _ActionPhase.idle;
      _message = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final running = _phase == _ActionPhase.running;
    final success = _phase == _ActionPhase.success;
    final failure = _phase == _ActionPhase.failure;
    final Color tint = failure ? colors.error : colors.primary;
    final IconData icon = success
        ? Icons.check_circle_rounded
        : failure
        ? Icons.error_outline_rounded
        : widget.icon;
    final String label = running
        ? '…'
        : (success || failure ? _message : widget.label);
    return Material(
      color: tint.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: running ? null : _run,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          constraints: const BoxConstraints(minWidth: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              running
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: tint),
                    )
                  : Icon(icon, size: 18, color: tint),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
