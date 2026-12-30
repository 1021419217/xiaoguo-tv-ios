import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../local_store.dart';
import '../../resource_settings_editor.dart';
import '../app_scope.dart';
import '../shell/app_shell.dart';
import '../theme/motion.dart';
import '../modules/modules_page.dart';
import '../users/users_view.dart';
import '../widgets/bar_button.dart';
import '../widgets/dsh_backdrop.dart';
import '../widgets/glass_app_bar.dart';
import '../widgets/focus_ring.dart';
import '../widgets/frosted_header.dart';
import '../widgets/group_card.dart';
import 'appearance_settings.dart';
import 'settings_rows.dart';
import 'settings_sections.dart';
import '../widgets/settings_hub_icon.dart';
import 'sources_view.dart';
typedef _Subpage = ({String title, WidgetBuilder body});
// 照 Telegram 截图的多彩 iOS 系统色：外观天蓝 / 播放蓝 / 账号靛紫 / 存储绿 /
// 历史紫 / 下载青 / 模块紫粉 / 诊断红 / 站源蓝 / 代理橙 / 关于灰 / 测速橙 / 文件夹天蓝。
const _tintOrange = SettingsHubTint.orange;
const _tintBlue = SettingsHubTint.blue;
const _tintIndigo = SettingsHubTint.violet;
const _tintGreen = SettingsHubTint.green;
const _tintPurple = SettingsHubTint.purple;
const _tintLightBlue = SettingsHubTint.lightBlue;
const _tintPinkViolet = SettingsHubTint.pinkViolet;
const _tintRed = SettingsHubTint.red;
const _tintGray = SettingsHubTint.gray;
const _tintTeal = SettingsHubTint.teal;
SettingsHubTint _tintOf(SettingsGroup group) => switch (group) {
      SettingsGroup.appearance => _tintLightBlue,
      SettingsGroup.playback => _tintBlue,
      SettingsGroup.users => _tintIndigo,
      SettingsGroup.storage => _tintGreen,
      SettingsGroup.download => _tintTeal,
      SettingsGroup.modules => _tintBlue,
      SettingsGroup.proxy => _tintOrange,
      SettingsGroup.about => _tintGray,
      SettingsGroup.diagnostics => _tintRed,
    };
void openUsers(BuildContext context, LocalStore store) => openPage<void>(
  context,
  (context) => settingsSplit(context)
      ? SettingsPage(store: store, initialGroup: SettingsGroup.users)
      : Scaffold(
          appBar: AppBar(title: Text(SettingsGroup.users.label)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 64),
            children: [
              UsersView(
                store: store,
                open: (title, body) => _openFullPage(context, title, body),
              ),
            ],
          ),
        ),
);
Future<void> openProxySettings(BuildContext context, LocalStore store) =>
    openPage<void>(context, (_) => _ProxySettingsPage(store: store));
class _ProxySettingsPage extends StatefulWidget {
  const _ProxySettingsPage({required this.store});
  final LocalStore store;
  @override
  State<_ProxySettingsPage> createState() => _ProxySettingsPageState();
}
class _ProxySettingsPageState extends State<_ProxySettingsPage> {
  ResourceSettingsEditor? _editor;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor ??= ResourceSettingsEditor(
      AppScope.of(context).repository,
      widget.store,
    )..load();
  }
  @override
  void dispose() {
    _editor?.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      // 无整条磨砂底板：44 圆形 chrome 返回钮浮动 + 内容顶部大字小字。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        flexibleSpace: const FrostedHeader(fill: true),
        leading: Padding(
          padding: const EdgeInsets.only(left: DshChrome.edgeInset),
          child: BarButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ),
      body: SafeArea(
        top: true,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 64),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, kToolbarHeight + 6, 8, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      SettingsGroup.proxy.label,
                      style: theme.textTheme.headlineLarge,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '网络与下载代理',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SettingsSection(
              group: SettingsGroup.proxy,
              store: widget.store,
              editor: _editor!,
              open: (title, body) => _openFullPage(context, title, body),
            ),
          ],
        ),
      ),
    );
  }
}
void _openFullPage(BuildContext context, String title, WidgetBuilder body) =>
    openPage<void>(
      context,
      (context) {
        final theme = Theme.of(context);
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: glassAppBar(titleSpacing: 0),
          body: SafeArea(
            top: true,
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(24, kToolbarHeight + 6, 24, 20),
                  child: Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.headlineLarge),
                  ),
                ),
                Expanded(child: body(context)),
              ],
            ),
          ),
        );
      },
    );
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    this.initialGroup = SettingsGroup.appearance,
    this.historyPage,
    this.downloadsPage,
  });
  final LocalStore store;
  final SettingsGroup initialGroup;
  final WidgetBuilder? historyPage;
  final WidgetBuilder? downloadsPage;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  ResourceSettingsEditor? _editor;
  final _groupsScope = FocusScopeNode(
    debugLabel: 'settings-groups',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _detailScope = FocusScopeNode(
    debugLabel: 'settings-detail',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _groupFocus = [for (final _ in SettingsGroup.values) FocusNode()];
  final _accountFocus = FocusNode(debugLabel: 'settings-source-accounts');
  final _modulesFocus = FocusNode(debugLabel: 'settings-modules');
  final _historyFocus = FocusNode(debugLabel: 'settings-history');
  final _downloadsFocus = FocusNode(debugLabel: 'settings-downloads');
  late var _group = widget.initialGroup;
  _Subpage? _subpage;
  FocusNode? _opener;
  var _detailFocused = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor ??= ResourceSettingsEditor(
      AppScope.of(context).repository,
      widget.store,
    )..load();
  }
  @override
  void dispose() {
    _editor?.dispose();
    _groupsScope.dispose();
    _detailScope.dispose();
    for (final node in _groupFocus) {
      node.dispose();
    }
    _accountFocus.dispose();
    _modulesFocus.dispose();
    _historyFocus.dispose();
    _downloadsFocus.dispose();
    super.dispose();
  }
  String _summary(SettingsGroup group) {
    final store = widget.store;
    final scope = AppScope.of(context);
    return switch (group) {
      SettingsGroup.appearance =>
        '${themeModes[store.themeMode] ?? '跟随系统'} · '
            '${displayModes[platformDisplayMode(store.displayMode)]}',
      SettingsGroup.playback => '倍速、清晰度、解码与手势',
      SettingsGroup.download =>
        Platform.isAndroid ? '默认画质、同时下载数量、自动导出' : '默认画质、VIP 集、同时下载数量',
      SettingsGroup.storage => '下载目录、清理缓存、删除全部数据',
      SettingsGroup.proxy => '连接方式、代理地址',
      SettingsGroup.users => '当前：${store.profile.name}',
      SettingsGroup.about =>
        scope.version.isEmpty ? '版本未知' : '版本 ${scope.version}',
      SettingsGroup.modules => '排序、测速、开关与恢复已删除的站源',
      SettingsGroup.diagnostics => '播放调试日记、备份与恢复',
    };
  }
  Widget _section(SettingsGroup group) => Theme(
    // 设置页行距收紧：SettingsTile 的 minTileHeight 已改成 48/64，
    // 这里再给 SwitchListTile 这类没写死高度的行补上 dense，一起变矮。
    data: Theme.of(context).copyWith(
      listTileTheme: const ListTileThemeData(dense: true),
    ),
    child: SettingsSection(
      group: group,
      store: widget.store,
      editor: _editor!,
      open: _open,
    ),
  );
  void _open(String title, WidgetBuilder body) {
    if (!settingsSplit(context)) {
      _openFullPage(context, title, body);
      return;
    }
    _opener = FocusManager.instance.primaryFocus;
    setState(() => _subpage = (title: title, body: body));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusDetail());
  }
  void _closeSubpage() {
    final opener = _opener;
    _opener = null;
    setState(() => _subpage = null);
    if (!AppScope.of(context).television) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (opener != null && opener.context != null) revealFocus(opener);
    });
  }
  void _select(SettingsGroup group) {
    if (group == _group) return;
    setState(() {
      _group = group;
      _subpage = null;
      _opener = null;
    });
  }
  FocusNode? _detailTarget({required bool resume}) {
    final last = _detailScope.focusedChild;
    if (resume && last != null && last.canRequestFocus) return last;
    final first = FocusTraversalGroup.of(
      context,
    ).findFirstFocus(_detailScope, ignoreCurrentFocus: true);
    return first == _detailScope ? null : first;
  }
  void _focusDetail() {
    if (!mounted || !AppScope.of(context).television) return;
    if (_detailTarget(resume: false) case final target?) revealFocus(target);
  }
  KeyEventResult _onGroupsKey(KeyEvent event) {
    if (event is KeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    final target = _detailTarget(resume: true);
    if (target == null) return KeyEventResult.ignored;
    revealFocus(target);
    return KeyEventResult.handled;
  }
  KeyEventResult _onDetailKey(KeyEvent event) {
    if (!AppScope.of(context).television ||
        event is KeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowLeft ||
        textFieldKeepsKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.focusInDirection(TraversalDirection.left)) {
      return KeyEventResult.handled;
    }
    revealFocus(_groupFocus[_group.index]);
    return KeyEventResult.handled;
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    // 照搬 dsh-Go 字阶：只留 400 / 600 两档、只用主题档位，
    // 层级靠字号 + 灰度（onSurfaceVariant），不靠满屏 700/800 堆重心。
    final scoped = theme.copyWith(
      textTheme: text.copyWith(
        bodyLarge: text.bodyLarge,
        bodyMedium: text.bodyMedium,
        bodySmall: text.bodySmall,
        titleMedium: text.titleMedium,
        titleSmall: text.titleSmall,
        labelLarge: text.labelLarge,
        labelMedium: text.labelMedium,
      ),
    );
    return Theme(
      data: scoped,
      child: settingsSplit(context) ? _split(context) : _phone(context),
    );
  }
  Widget _phone(BuildContext context) => Scaffold(
    // 无整条磨砂底板、无玻璃标题胶囊：内容顶部 26/600 大字 + 14 灰副标题。
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      surfaceTintColor: Colors.transparent,
      flexibleSpace: const FrostedHeader(fill: true),
      automaticallyImplyLeading: false,
    ),
    body: SafeArea(
      top: true,
      bottom: false,
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          // 站源与诊断按用户要求收进「常用」，紧跟模块入口，不再单独成组。
          final groups = [
            for (final group in SettingsGroup.values)
              if (group != SettingsGroup.modules &&
                  group != SettingsGroup.diagnostics)
                group,
          ];
          // 每 3 个分组一段，段名按内容归组，恢复分类小标题增强层次个性。
          const sectionSize = 3;
          const sections = ['界面与播放', '设备与数据', '账号与关于'];
          final theme = Theme.of(context);
          return ListView(
            // 底部留出悬浮胶囊导航的空间，避免最后一项被遮住。
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(8, kToolbarHeight + 6, 8, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '设置',
                        style: theme.textTheme.headlineLarge,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '外观、播放、站源与下载',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.historyPage != null || widget.downloadsPage != null) ...[
                const SectionHeader(
                  title: '内容',
                  padding: EdgeInsets.fromLTRB(4, 2, 8, 6),
                ),
                GroupCard(
                  children: [
                    if (widget.historyPage != null)
                      SettingsTile(
                        compact: true,
                        icon: Icons.history_rounded,
                        glyph: SettingsHubGlyph.history,
                        iconColor: _tintPurple,
                        title: '历史',
                        subtitle: '看过的剧集与播放进度',
                        onTap: () =>
                            openPage<void>(context, widget.historyPage!),
                      ),
                    if (widget.downloadsPage != null)
                      SettingsTile(
                        compact: true,
                        icon: Icons.download_rounded,
                        glyph: SettingsHubGlyph.download,
                        iconColor: _tintTeal,
                        title: '下载管理',
                        subtitle: '下载中、已下载与合并任务',
                        onTap: () =>
                            openPage<void>(context, widget.downloadsPage!),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              const SectionHeader(
                title: '常用',
                padding: EdgeInsets.fromLTRB(4, 2, 8, 6),
              ),
              GroupCard(
                children: [
                  SettingsTile(
                    compact: true,
                    icon: Icons.extension_rounded,
                    glyph: SettingsHubGlyph.modules,
                    iconColor: _tintPinkViolet,
                    title: '模块',
                    subtitle: '安装、更新、导出模块，以及站源开关',
                    onTap: () => openPage<void>(
                      context,
                      (_) => ModulesPage(store: widget.store),
                    ),
                  ),
                  SettingsTile(
                    compact: true,
                    icon: Icons.manage_accounts,
                    glyph: SettingsHubGlyph.sourceAccounts,
                    iconColor: _tintIndigo,
                    title: '站源账号',
                    subtitle: '登录需要账号的站源（通用登录）',
                    onTap: _openSourceAccounts,
                  ),
                  SettingsTile(
                    compact: true,
                    icon: SettingsGroup.diagnostics.icon,
                    glyph: SettingsGroup.diagnostics.glyph,
                    iconColor: _tintOf(SettingsGroup.diagnostics),
                    title: SettingsGroup.diagnostics.label,
                    subtitle: _summary(SettingsGroup.diagnostics),
                    onTap: () => _openGroup(SettingsGroup.diagnostics),
                  ),
                ],
              ),
              for (
                var section = 0;
                section * sectionSize < groups.length;
                section++
              ) ...[
                SectionHeader(
                  title: sections[section],
                  padding: const EdgeInsets.fromLTRB(4, 18, 8, 8),
                ),
                GroupCard(
                  children: [
                    for (
                      var i = section * sectionSize;
                      i < groups.length && i < (section + 1) * sectionSize;
                      i++
                    )
                      SettingsTile(
                        compact: true,
                        icon: groups[i].icon,
                        glyph: groups[i].glyph,
                        iconColor: _tintOf(groups[i]),
                        title: groups[i].label,
                        subtitle: _summary(groups[i]),
                        onTap: () => _openGroup(groups[i]),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
  void _openGroup(SettingsGroup group) => openPage<void>(
    context,
    (pageContext) => Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        flexibleSpace: const FrostedHeader(fill: true),
        leading: Padding(
          padding: const EdgeInsets.only(left: DshChrome.edgeInset),
          child: BarButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            // 手机/电视形态下分组页被 push 到「根」Navigator，必须用本页
            // 自己的 context 出栈。若误用设置主页的 context，pop 的会是
            // 「设置」tab 自己的 Navigator，把它的初始页弹空，返回后底栏
            // 还在、内容区却全黑（IndexedStack 那一格变空白）。
            onPressed: () => Navigator.pop(pageContext),
          ),
        ),
      ),
      body: SafeArea(
        top: true,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, kToolbarHeight + 6, 8, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      group.label,
                      style: Theme.of(pageContext).textTheme.headlineLarge,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '设置  ›  ${group.label}',
                    style: Theme.of(pageContext).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(pageContext).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            _section(group),
          ],
        ),
      ),
    ),
  );
  /// 站源账号：通用登录入口。模块声明 account 能力后才会在里面列出登录按钮；
  /// 没有此类站源时给出空态说明，避免用户以为改动没生效。
  void _openSourceAccounts() => openPage<void>(
    context,
    (pageContext) => Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        flexibleSpace: const FrostedHeader(fill: true),
        leading: Padding(
          padding: const EdgeInsets.only(left: DshChrome.edgeInset),
          child: BarButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onPressed: () => Navigator.pop(pageContext),
          ),
        ),
      ),
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24, kToolbarHeight + 6, 24, 20),
              child: Semantics(
                header: true,
                child: Text(
                  '站源账号',
                  style: Theme.of(pageContext).textTheme.headlineLarge,
                ),
              ),
            ),
            Expanded(child: SourceAccountsView(store: widget.store)),
          ],
        ),
      ),
    ),
  );
  Widget _split(BuildContext context) {
    final television = AppScope.of(context).television;
    return PopScope(
      canPop: _subpage == null && !(television && _detailFocused),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_subpage != null) {
          _closeSubpage();
        } else {
          revealFocus(_groupFocus[_group.index]);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 280,
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: (_, event) => _onGroupsKey(event),
                  child: FocusScope(
                    node: _groupsScope,
                    child: _groupList(television),
                  ),
                ),
              ),
              Expanded(
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (focused) =>
                      setState(() => _detailFocused = focused),
                  onKeyEvent: (_, event) => _onDetailKey(event),
                  child: FocusScope(
                    node: _detailScope,
                    child: _detail(television),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _groupList(bool television) {
    final left = television ? televisionInset : 16.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(left, television ? 27 : 20, 12, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              spacing: 4,
              children: [
                // 分栏形态（电脑/电视）不再放返回键：这里 pop 的是设置 tab 自己的
                // 根路由，点了整页被弹空成全黑（侧栏还在、内容区永远黑了）。
                // 电脑端左侧主导航可随时切走，电视端由遥控器返回键/焦点导航处理。
                Padding(
                  padding: EdgeInsets.only(left: television ? 8 : 0),
                  child: Text(
                    '设置',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: ListView(
              padding: television
                  ? const EdgeInsets.fromLTRB(televisionInset, 4, 16, 27)
                  : const EdgeInsets.fromLTRB(16, 4, 12, 24),
              children: _groupItems(television),
            ),
          ),
        ),
      ],
    );
  }
  /// 与手机端设置页一致：内容（历史/下载管理）、常用（模块/站源账号/诊断）、其余分组。
  /// 旧版桌面侧栏直接罗列枚举：模块那组还叫「站源」且内容为空（SettingsSection 无该分支），
  /// 也没有「模块」页面入口，导致电脑端找不到模块管理。
  List<Widget> _groupItems(bool television) {
    Widget entry({
      required String key,
      required String label,
      required IconData icon,
      required SettingsHubGlyph glyph,
      required SettingsHubTint color,
      required FocusNode node,
      required VoidCallback onTap,
    }) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: _GroupItem(
        key: ValueKey(key),
        label: label,
        icon: icon,
        glyph: glyph,
        iconColor: color,
        selected: false,
        focusNode: node,
        autofocus: false,
        onTap: onTap,
        onFocus: null,
      ),
    );
    void openFull(WidgetBuilder builder) => openPage<void>(context, builder);
    // 与手机端设置主页同一套分组与彩色圆角方块图标（配色同 SettingsHubTint）。
    final groups = [
      for (final group in SettingsGroup.values)
        if (group != SettingsGroup.modules &&
            group != SettingsGroup.diagnostics)
          group,
    ];
    return [
      if (widget.historyPage != null)
        entry(
          key: 'settings-history',
          label: '历史',
          icon: Icons.history_rounded,
          glyph: SettingsHubGlyph.history,
          color: _tintPurple,
          node: _historyFocus,
          onTap: () => openFull(widget.historyPage!),
        ),
      if (widget.downloadsPage != null)
        entry(
          key: 'settings-downloads',
          label: '下载管理',
          icon: Icons.download_rounded,
          glyph: SettingsHubGlyph.download,
          color: _tintTeal,
          node: _downloadsFocus,
          onTap: () => openFull(widget.downloadsPage!),
        ),
      entry(
        key: 'settings-modules',
        label: '模块',
        icon: Icons.extension_rounded,
        glyph: SettingsHubGlyph.modules,
        color: _tintPinkViolet,
        node: _modulesFocus,
        onTap: () => openFull((_) => ModulesPage(store: widget.store)),
      ),
      entry(
        key: 'settings-source-accounts',
        label: '站源账号',
        icon: Icons.manage_accounts,
        glyph: SettingsHubGlyph.personCircle,
        color: _tintIndigo,
        node: _accountFocus,
        onTap: _openSourceAccounts,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _GroupItem(
          key: const ValueKey('settings-diagnostics'),
          label: SettingsGroup.diagnostics.label,
          icon: SettingsGroup.diagnostics.icon,
          glyph: SettingsGroup.diagnostics.glyph,
          iconColor: _tintOf(SettingsGroup.diagnostics),
          selected: _group == SettingsGroup.diagnostics,
          focusNode: _groupFocus[SettingsGroup.diagnostics.index],
          autofocus: television && _group == SettingsGroup.diagnostics,
          onTap: () => _select(SettingsGroup.diagnostics),
          onFocus: television
              ? () => _select(SettingsGroup.diagnostics)
              : null,
        ),
      ),
      for (final (index, group) in groups.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _GroupItem(
            key: ValueKey('settings-${group.name}'),
            label: group.label,
            icon: group.icon,
            glyph: group.glyph,
            iconColor: _tintOf(group),
            selected: group == _group,
            focusNode: _groupFocus[group.index],
            autofocus: television && group == _group,
            onTap: () => _select(group),
            onFocus: television ? () => _select(group) : null,
          ),
        ),
    ];
  }
  Widget _detail(bool television) {
    final subpage = _subpage;
    final top = television ? 27.0 : 20.0;
    final right = television ? televisionInset : 24.0;
    final content = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 8, right, television ? 27 : 32),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _section(_group),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: subpage != null,
          child: ExcludeFocus(
            excluding: subpage != null,
            child: _PaneSwitcher(
              duration: television ? Duration.zero : Motion.medium,
              offset: const Offset(0, 0.02),
              child: Column(
                key: ValueKey(_group),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DetailHeader(title: _group.label, top: top, right: right),
                  Expanded(child: content),
                ],
              ),
            ),
          ),
        ),
        if (subpage != null)
          Column(
            key: ValueKey(subpage.title),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DetailHeader(
                title: subpage.title,
                top: top,
                right: right,
                onBack: television ? null : _closeSubpage,
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: 8, right: right - 16),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 776),
                      child: subpage.body(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
/// 分组详情切换动画（小果原有，保留）：淡入 + 轻微上滑。
class _PaneSwitcher extends StatelessWidget {
  const _PaneSwitcher({
    required this.duration,
    required this.offset,
    required this.child,
  });
  final Duration duration;
  final Offset offset;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, duration),
    reverseDuration: Motion.of(context, Motion.short),
    switchInCurve: Motion.enter,
    switchOutCurve: Motion.exit,
    layoutBuilder: (current, previous) => Stack(
      fit: StackFit.expand,
      children: [
        for (final child in previous) _inert(child, true),
        if (current != null) _inert(current, false),
      ],
    ),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: offset, end: Offset.zero).animate(animation),
        child: child,
      ),
    ),
    child: child,
  );
  // 新旧内容保持同一层级和同一 key，切换时不会重建内部状态
  static Widget _inert(Widget child, bool inert) => ExcludeFocus(
    key: child.key,
    excluding: inert,
    child: IgnorePointer(
      ignoring: inert,
      child: ExcludeSemantics(excluding: inert, child: child),
    ),
  );
}
class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.title,
    required this.top,
    required this.right,
    this.onBack,
  });
  final String title;
  final double top;
  final double right;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(onBack == null ? 24 : 16, top, right, 0),
    child: SizedBox(
      height: 48,
      child: Row(
        spacing: 4,
        children: [
          if (onBack != null)
            BarButton(
              icon: Icons.arrow_back_rounded,
              tooltip: '返回',
              onPressed: onBack,
            ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
class _GroupItem extends StatelessWidget {
  const _GroupItem({
    super.key,
    required this.label,
    required this.selected,
    required this.focusNode,
    required this.autofocus,
    required this.onTap,
    required this.onFocus,
    this.icon,
    this.glyph,
    this.iconColor,
  });
  final String label;
  final bool selected;
  final FocusNode focusNode;
  final bool autofocus;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  /// 分栏侧栏的彩色圆角方块图标（与手机端设置主页同一套渐变色块）。
  final IconData? icon;
  final SettingsHubGlyph? glyph;
  final SettingsHubTint? iconColor;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final television = AppScope.of(context).television;
    final item = FocusPill(
      focusNode: focusNode,
      selected: selected,
      textStyle: theme.textTheme.titleSmall?.copyWith(
        fontSize: 16,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        letterSpacing: -0.2,
        color: theme.colorScheme.onSurface,
      ),
      child: InkWell(
        focusNode: focusNode,
        autofocus: autofocus,
        focusColor: television ? Colors.transparent : null,
        onTap: onTap,
        onFocusChange: (focused) {
          if (focused) onFocus?.call();
        },
        child: Container(
          height: 48,
          padding: EdgeInsets.only(left: icon == null ? 20 : 14, right: 16),
          alignment: Alignment.centerLeft,
          child: Row(
            spacing: 10,
            children: [
              if (icon case final icon?)
                SettingsHubIcon(
                  icon: icon,
                  glyph: glyph,
                  tint: iconColor ?? SettingsHubTint.warm,
                  size: 36,
                ),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      child: television ? item : FocusRing(radius: 24, scale: 1, child: item),
    );
  }
}
