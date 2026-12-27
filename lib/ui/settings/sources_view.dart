import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_device.dart';
import '../../core_bridge.dart';
import '../../local_store.dart';
import '../../models.dart';
import '../../source_account.dart';
import '../../verify_repair.dart';
import '../app_scope.dart';
import '../widgets/focus_ring.dart';
import '../widgets/group_card.dart';
import '../widgets/settings_hub_icon.dart';
import 'settings_rows.dart';
import 'source_account_view.dart';
import '../widgets/glass_dialog.dart';
import '../widgets/app_snack_bar.dart';

/// 站源管理：开关、拖动排序、删除、测速。
///
/// 排序与删除都是本机偏好（存在 settings 里），不影响内置清单；
/// 安装模块后新出现的源会自动补在末尾，删掉的源也能通过重装模块恢复。
class SourcesView extends StatefulWidget {
  const SourcesView({super.key, required this.store});
  final LocalStore store;

  @override
  State<SourcesView> createState() => _SourcesViewState();
}

class _SourcesViewState extends State<SourcesView> {
  bool _testing = false;
  Map<String, int?> _latency = const {};

  LocalStore get _store => widget.store;

  Future<void> _toggle(String id, bool value) {
    final repository = AppScope.of(context).repository;
    return saveSetting(context, () async {
      await _store.setSourceEnabled(id, value);
      if (!value && repository.supportsDownloads) {
        await repository.controlDownloads('pauseSource', id: id);
      }
    });
  }

  Future<void> _remove(SourceSite site) async {
    final confirmed = await showGlassDialog(
      context: context,
      title: '彻底删除「${site.name}」？',
      message:
          '将永久删除这个站源在本机的追剧、观看记录和已下载的视频，无法恢复。'
          '站源模块本身不会被卸载，之后可从「设置 › 模块」重新安装。',
      confirmLabel: '彻底删除',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    await saveSetting(context, () async {
      final repository = AppScope.of(context).repository;
      // 先暂停并删除该源的下载任务与文件，再清本机追剧/历史/偏好。
      if (repository.supportsDownloads) {
        await repository.eraseSourceDownloads(site.id);
      }
      await _store.eraseSourceData(site.id);
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    final sites = [..._store.permittedSources];
    if (oldIndex < 0 || oldIndex >= sites.length) return;
    newIndex = newIndex.clamp(0, sites.length - 1);
    final moved = sites.removeAt(oldIndex);
    sites.insert(newIndex, moved);
    unawaited(
      saveSetting(
        context,
        () => _store.setSourceOrder([for (final site in sites) site.id]),
      ),
    );
  }

  /// 逐个源请求一次分类列表来测连通性与响应耗时；8 路并发，单项最多 8 秒。
  Future<void> _runSpeedTest() async {
    if (_testing) return;
    final repository = AppScope.of(context).repository;
    final sites = _store.permittedSources;
    setState(() {
      _testing = true;
      _latency = const {};
    });
    final results = <String, int?>{};
    final queue = [...sites];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final site = queue.removeAt(0);
        final watch = Stopwatch()..start();
        try {
          await repository
              .categories(site.id, force: true)
              .timeout(const Duration(seconds: 8));
          results[site.id] = watch.elapsedMilliseconds;
        } catch (_) {
          results[site.id] = null;
        }
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _latency = results;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final admin = _store.profile.admin;
      final sites = _store.permittedSources;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (!admin) ...[
            const _Note('需要管理员才能调整站源'),
            const SizedBox(height: 12),
          ],
          _speedCard(sites),
          const SizedBox(height: 12),
          if (sites.isEmpty)
            const _Note('还没有可用的站源，先在「模块」里安装站源模块。')
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: sites.length,
              onReorderItem: admin ? _reorder : (_, _) {},
              itemBuilder: (context, index) {
                final site = sites[index];
                return Padding(
                  key: ValueKey(site.id),
                  padding: EdgeInsets.only(
                    bottom: index == sites.length - 1 ? 0 : 8,
                  ),
                  child: _SourceRow(
                    site: site,
                    index: index,
                    enabled: _store.sourceEnabled(site.id),
                    latency: _latency[site.id],
                    tested: _latency.containsKey(site.id),
                    dragEnabled: admin && sites.length > 1,
                    onChanged: admin
                        ? (value) => _toggle(site.id, value)
                        : null,
                    onDelete: admin ? () => _remove(site) : null,
                  ),
                );
              },
            ),
          const SizedBox(height: 12),
          const _Note(
            '关闭的站源不在发现、搜索、追剧、观看记录和下载中显示，记录保留，重新开启后恢复。'
            '删除会永久清除该源的追剧、观看记录和下载，无法恢复；站源模块本身保留，'
            '之后可从「设置 › 模块」重新安装。长期按住的拖动按钮可以调整顺序。',
          ),
        ],
      );
    },
  );

  Widget _speedCard(List<SourceSite> sites) => SettingsCard(
    children: [
      SettingsTile(
        icon: Icons.speed_rounded,
        glyph: SettingsHubGlyph.speed,
        iconColor: SettingsHubTint.orange,
        title: _testing ? '正在测源…' : '站源测速',
        subtitle: _testing
            ? '正在请求各站源的分类接口'
            : _latency.isEmpty
            ? '检测每个站源能否连通以及响应速度'
            : '绿色快 / 橙色一般 / 红色慢 / 灰色不可用',
        enabled: !_testing && sites.isNotEmpty,
        onTap: _testing || sites.isEmpty ? null : _runSpeedTest,
        trailing: _testing
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
      ),
    ],
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.site,
    required this.index,
    required this.enabled,
    required this.latency,
    required this.tested,
    required this.dragEnabled,
    required this.onChanged,
    required this.onDelete,
  });

  final SourceSite site;
  final int index;
  final bool enabled;
  final int? latency;
  final bool tested;
  final bool dragEnabled;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: TileFocus(
        builder: (focusNode) => ListTile(
          focusNode: focusNode,
          minTileHeight: 72,
          contentPadding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          leading: dragEnabled
              ? ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : const SizedBox(width: 12),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  site.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (tested) ...[
                const SizedBox(width: 8),
                _LatencyBadge(latency: latency),
              ],
              if (!site.available) ...[
                const SizedBox(width: 8),
                Text(
                  '未安装',
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            site.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: onChanged == null ? null : () => onChanged!(!enabled),
          trailing: ExcludeFocus(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onDelete != null)
                  IconButton(
                    tooltip: '删除',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                Switch(value: enabled, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LatencyBadge extends StatelessWidget {
  const _LatencyBadge({required this.latency});
  final int? latency;

  @override
  Widget build(BuildContext context) {
    final int? value = latency;
    final Color color;
    final String label;
    if (value == null) {
      color = Colors.grey;
      label = '不可用';
    } else if (value < 400) {
      color = const Color(0xFF34C759);
      label = '$value ms';
    } else if (value < 1200) {
      color = const Color(0xFFFF9F0A);
      label = '$value ms';
    } else {
      color = const Color(0xFFFF453A);
      label = '$value ms';
    }
    return Text(
      label,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}

/// 91porn 账号卡片：它的登录态是 WebView 过验证后的整站 cookie，
/// 走的是 challengeCredential 而非通用 account 接口，所以单独做成一张卡。
/// 逻辑参考 iDuanJu「我的」页：显示用户名 + 登录状态，能登录/退出。
class _ChallengeAccountCard extends StatefulWidget {
  const _ChallengeAccountCard({required this.admin});
  final bool admin;

  @override
  State<_ChallengeAccountCard> createState() => _ChallengeAccountCardState();
}

class _ChallengeAccountCardState extends State<_ChallengeAccountCard> {
  static const _source = 'p91';
  static const _host = 'www.91porn.com';

  SourceLoginStatus _status = const SourceLoginStatus();
  bool _busy = false;
  bool _checked = false;

  AppRepository get _repository => AppScope.of(context).repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final status = await _repository.challengeStatus(_source, _host).catchError(
      (_) => const SourceLoginStatus(),
    );
    if (mounted) setState(() { _status = status; _checked = true; });
  }

  Future<void> _login() async {
    if (!widget.admin) return;
    setState(() => _busy = true);
    try {
      // 只有首页是年龄确认、不触发 Cloudflare，和发现页一致用被拦下的 URL。
      final blocked = await _repository.blockedUrl(_host);
      final verifyUrl = blocked.isNotEmpty ? blocked : 'https://$_host/';
      final solved = await AppDevice.solveChallenge(verifyUrl, _host);
      if (solved == null) {
        if (mounted) _say('没有拿到通行 cookie，可以再点一次「去登录」');
        return;
      }
      final saved = await _repository.saveChallenge(
        _host,
        solved.cookie,
        userAgent: solved.userAgent,
      );
      if (!saved && mounted) {
        _say('验证结果没能写入，请再试一次');
        return;
      }
      // 让模块下一次请求能命中刚验证过的页面，避免登录完仍旧 403。
      await primeVerifyPages(_repository, [verifyUrl], _host);
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    if (!widget.admin) return;
    setState(() => _busy = true);
    try {
      await _repository.clearChallenge(_source, _host);
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      appSnackBar(context, content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loggedIn = _status.loggedIn;
    final name = _status.userName;
    return SettingsCard(
      children: [
        ListTile(
          leading: CircleAvatar(
            backgroundColor: colors.primary.withValues(alpha: 0.14),
            child: Icon(Icons.person_rounded, color: colors.primary, size: 22),
          ),
          title: Text(
            loggedIn && name.isNotEmpty ? name : '91Porn',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          subtitle: Text(
            !_checked
                ? '正在读取登录状态…'
                : loggedIn
                ? '登录状态有效，可访问最新视频'
                : '未登录 · 仅可浏览 7 天前的视频',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
          trailing: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : FocusRing(
                  radius: 20,
                  child: FilledButton.tonalIcon(
                    onPressed: widget.admin ? (loggedIn ? _logout : _login) : null,
                    icon: Icon(loggedIn ? Icons.logout_rounded : Icons.login_rounded, size: 17),
                    label: Text(loggedIn ? '退出' : '登录'),
                  ),
                ),
        ),
      ],
    );
  }
}

class SourceAccountsView extends StatelessWidget {
  const SourceAccountsView({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final admin = store.profile.admin;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _ChallengeAccountCard(admin: admin),
          const SizedBox(height: 12),
          if (!admin) ...[
            const _Note('需要管理员才能登录或退出站源账号'),
            const SizedBox(height: 12),
          ],
          ...[
            for (final site in SourceSite.values.where((s) => s.account))
              SettingsCard(
                children: [
                  SourceAccountButton(
                    source: site.id,
                    sourceName: site.name,
                    admin: admin,
                  ),
                ],
              ),
            if (!SourceSite.values.any((s) => s.account))
              const _Note(
                '除上方需要人机验证的站源外，其余已安装站源目前都不需要账号登录；'
                '以后安装了需要账号登录的站源，登录入口会自动出现在这里和对应模块的卡片上。',
              ),
          ],
        ],
      );
    },
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        height: 1.6,
      ),
    ),
  );
}
