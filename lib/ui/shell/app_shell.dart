import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../download_converter.dart';
import '../../download_overview.dart';
import '../../follow_updater.dart';
import '../../local_store.dart';
import '../../live/live_page.dart';
import '../../models.dart';
import '../app_scope.dart';
import '../explore/explore_page.dart';
import '../explore/source_actions.dart';
import '../downloads/downloads_page.dart';
import '../follow/follow_page.dart';
import '../history/history_page.dart';
import '../settings/settings_page.dart';
import '../update_prompt.dart';
import '../modules/module_install.dart';
import '../widgets/bar_button.dart';
import '../theme/motion.dart';
import '../widgets/focus_ring.dart';
import '../widgets/motion/motion_widgets.dart';
import '../widgets/source_bar.dart';
import '../../haptics.dart';
import '../widgets/app_snack_bar.dart';

enum AppTab {
  explore('发现', Icons.explore_outlined, Icons.explore),
  follow('追剧', Icons.bookmark_border_rounded, Icons.bookmark_rounded),
  live('直播', Icons.live_tv_outlined, Icons.live_tv_rounded),
  settings('设置', Icons.tune_rounded, Icons.tune_rounded);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

Future<T?> openPage<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(
      context,
      rootNavigator: switch (AppScope.formFactorOf(context)) {
        FormFactor.phone || FormFactor.television => true,
        FormFactor.pad || FormFactor.window => false,
      },
    ).push(MaterialPageRoute<T>(builder: builder));

class ShellForeground extends InheritedWidget {
  const ShellForeground({
    super.key,
    required this.foreground,
    required super.child,
  });
  final bool foreground;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ShellForeground>()
          ?.foreground ??
      true;

  @override
  bool updateShouldNotify(ShellForeground oldWidget) =>
      foreground != oldWidget.foreground;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store});
  final LocalStore store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  /// 底部 tab 切换过渡（爱短剧同款动效）：
  /// ① 页面层 18pt 方向性滑入 + 淡入 + 轻微缩放；
  /// ② 一层短促的暗色「阴影遮罩」从 0.28 扫到 0，制造柔和的压暗过渡；
  /// ③ 曲线 cubic-bezier(0.32, 0.72, 0, 1)，420ms（见 DesignKit.continuityCapsule）。
  /// 初始停在完成态，切换时 forward(from: 0) 重播；减少动画/电视端降为 150ms。
  late final AnimationController _tabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1.0,
  );
  static const Cubic _tabCurve = Cubic(0.32, 0.72, 0, 1);
  int _tabDirection = 1;

  final _heroes = [
    for (final _ in AppTab.values) MaterialApp.createMaterialHeroController(),
  ];
  final _navigators = [
    for (final _ in AppTab.values) GlobalKey<NavigatorState>(),
  ];
  final _tabFocus = [for (final _ in AppTab.values) FocusNode()];
  final _tabScrolls = [for (final _ in AppTab.values) ScrollController()];

  final _settingsEntry = FocusNode();
  final _followEntry = FocusNode();
  final _header = FocusNode();
  final _televisionTabs = GlobalKey();
  final _explore = GlobalKey<ExplorePageState>();
  var _tab = AppTab.explore;
  var _headerFocused = false;
  FocusNode? _lastFocus;
  Timer? _exitWindow;
  DownloadOverview? _downloads;
  DownloadConverter? _converter;
  FollowUpdater? _followUpdater;

  NavigatorState? get _navigator => _navigators[_tab.index].currentState;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_followFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(offerRestoredModules(context, widget.store));
      runStartupChecks(context, widget.store);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _downloads ??= DownloadOverview(
      AppScope.of(context).repository,
      widget.store,
    );
    _converter ??= DownloadConverter(
      AppScope.of(context).repository,
      _downloads!,
    );
    // 登记给详情页等其它入口用（「已加入下载」提示里的「去下载」）。
    DownloadServices.overview = _downloads;
    DownloadServices.converter = _converter;
    DownloadServices.repository = AppScope.of(context).repository;
    _followUpdater ??= FollowUpdater(
      AppScope.of(context).repository,
      widget.store,
    )..start();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_followFocus);
    for (final node in _tabFocus) {
      node.dispose();
    }
    for (final scroll in _tabScrolls) {
      scroll.dispose();
    }
    for (final hero in _heroes) {
      hero.dispose();
    }

    _settingsEntry.dispose();
    _followEntry.dispose();
    _header.dispose();
    _exitWindow?.cancel();
    // 只在登记的仍是自己这份时才清空。AppShell 重建时新实例的
    // didChangeDependencies 可能先于旧实例 dispose 执行，无条件清空会把
    // 新实例刚登记的值抹掉，之后「去下载」就点不动了。
    if (identical(DownloadServices.overview, _downloads)) {
      DownloadServices.overview = null;
      DownloadServices.converter = null;
      DownloadServices.repository = null;
    }
    _converter?.dispose();
    _downloads?.dispose();
    _followUpdater?.dispose();
    _tabAnim.dispose();
    super.dispose();
  }

  List<AppTab> get _tabs => AppTab.values;

  void _select(AppTab tab) {
    if (tab == _tab) return;
    // 按 tab 顺序决定新页从左侧还是右侧滑入，和首页滑分类的方向感一致。
    _tabDirection = tab.index > _tab.index ? 1 : -1;
    _tabAnim.forward(from: 0);
    setState(() => _tab = tab);
  }

  /// 只包裹绘制层：IndexedStack 仍保留各 tab 独立的 Navigator 栈与页面状态，
  /// 动画期间新页从反侧滑入 18px（爱短剧同款）、淡入并轻微放大回原尺寸。
  /// 另外叠一层短促的暗色遮罩，随切换从 0.28 淡出到 0，制造柔和的压暗过渡，
  /// 也就是爱短剧切底栏时那层「阴影遮罩」的观感。底栏与顶栏不动。
  Widget _animatedPages(Widget child) => AnimatedBuilder(
    animation: _tabAnim,
    child: child,
    builder: (context, pages) {
      final raw = _tabAnim.value;
      final reduced = Motion.reduced(context);
      final t = reduced ? 1.0 : _tabCurve.transform(raw);
      final slide = (1 - t) * 18.0 * _tabDirection;
      final veil = reduced ? 0.0 : (1 - raw) * 0.28;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          Transform.translate(
            offset: Offset(slide, 0),
            child: Transform.scale(
              scale: 0.99 + 0.01 * t,
              child: Opacity(opacity: 0.6 + 0.4 * t, child: pages),
            ),
          ),
          if (veil > 0.002)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Color(0xFF000000).withValues(alpha: veil),
                ),
              ),
            ),
        ],
      );
    },
  );

  void _tap(AppTab tab) {
    if (tab != _tab) return _select(tab);
    final navigator = _navigator;
    if (navigator != null && navigator.canPop()) {
      return navigator.popUntil((route) => route.isFirst);
    }
    // 全剧TV 同款手感：再次点当前 tab 触发回顶 / 刷新时给一次轻震。
    unawaited(Haptics.tick());
    if (tab == AppTab.explore) return _explore.currentState?.reselect();
    for (final position in _tabScrolls[tab.index].positions) {
      if (position.pixels <= position.minScrollExtent) continue;
      unawaited(
        position.animateTo(
          position.minScrollExtent,
          duration: Motion.of(context, Motion.long),
          curve: Motion.enter,
        ),
      );
    }
  }

  void _followFocus() {
    final previous = _lastFocus;
    final focused = _lastFocus = FocusManager.instance.primaryFocus;
    final index = _tabFocus.indexWhere((node) => node == focused);
    if (index < 0) return;
    if (previous?.ancestors.contains(_header) ?? false) {
      _select(AppTab.values[index]);
    } else if (index != _tab.index) {
      _tabFocus[_tab.index].requestFocus();
    }
  }

  Future<void> _back() async {
    final navigator = _navigator;
    if (navigator != null && await navigator.maybePop()) return;
    if (!mounted) return;
    final television = AppScope.of(context).television;
    if (_tab == AppTab.explore && (!television || _headerFocused)) {
      _armExit();
      return;
    }
    if (_tab == AppTab.explore) _explore.currentState?.refresh();
    _select(AppTab.explore);
    if (television) _tabFocus.first.requestFocus();
  }

  void _armExit() {
    const window = Duration(seconds: 2);
    setState(() {
      _exitWindow = Timer(window, () {
        if (mounted) setState(() => _exitWindow = null);
      });
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        appSnackBar(context, content: Text('再按一次返回退出应用'), duration: window),
      );
  }

  Widget _root(AppTab tab) => switch (tab) {
    AppTab.explore => ExplorePage(key: _explore, store: widget.store),
    // 追剧作为底栏根页：不带返回箭头（standalone=false），焦点交回底栏入口。
    AppTab.follow => FollowPage(
      store: widget.store,
      entryFocus: _followEntry,
      onExitUp: _followEntry.requestFocus,
    ),
    AppTab.live => LivePage(
      repository: sharedLiveRepository(),
      store: liveStoreFor(widget.store),
      bottomInset: AppScope.formFactorOf(context) == FormFactor.phone ? 88 : 0,
    ),
    AppTab.settings => SettingsPage(
      store: widget.store,
      historyPage: (_) => HistoryPage(store: widget.store),
      downloadsPage: (_) => DownloadsPage(
        store: widget.store,
        downloads: _downloads!,
        converter: _converter!,
      ),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final stack = _animatedPages(
      NotificationListener<NavigationNotification>(
        onNotification: (_) {
          setState(() {});
          return false;
        },
        child: IndexedStack(
          index: _tab.index,
          children: [
            for (final tab in AppTab.values)
              _TabFade(
                selected: tab == _tab,
                child: HeroControllerScope(
                  controller: _heroes[tab.index],
                  child: Navigator(
                    key: _navigators[tab.index],
                    routeTraversalEdgeBehavior:
                        TraversalEdgeBehavior.parentScope,
                    routeDirectionalTraversalEdgeBehavior:
                        TraversalEdgeBehavior.parentScope,
                    onGenerateInitialRoutes: (_, _) => [
                      MaterialPageRoute<void>(
                        builder: (_) => PrimaryScrollController(
                          controller: _tabScrolls[tab.index],
                          child: _root(tab),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final pages = ShellForeground(
      foreground: ModalRoute.of(context)?.isCurrent ?? true,
      child: stack,
    );
    final television = AppScope.of(context).television;
    final tabs = _tabs;
    if (!tabs.contains(_tab)) _tab = AppTab.explore;
    final covered = _navigator?.canPop() ?? false;
    return PopScope(
      canPop:
          _exitWindow != null &&
          _tab == AppTab.explore &&
          !covered &&
          (!television || _headerFocused),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: switch (AppScope.formFactorOf(context)) {
        FormFactor.phone => Scaffold(
          body: pages,
          extendBody: true,
          bottomNavigationBar: covered ? null : _GlassBottomBar(
            tabs: tabs,
            selected: _tab,
            badged: _badged,
            onTap: (tab) {
              unawaited(Haptics.tick());
              _tap(tab);
            },
          ),
        ),
        FormFactor.pad || FormFactor.window => _wide(pages),
        FormFactor.television => Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                if (!covered)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      televisionInset,
                      27,
                      televisionInset,
                      8,
                    ),
                    child: Focus(
                      focusNode: _header,
                      canRequestFocus: false,
                      skipTraversal: true,
                      onFocusChange: (focused) =>
                          setState(() => _headerFocused = focused),
                      onKeyEvent: (_, event) {
                        final entry = switch (_tab) {
                          AppTab.settings => _settingsEntry,
                          AppTab.explore ||
                          AppTab.follow ||
                          AppTab.live => null,
                        };
                        if (event is KeyUpEvent ||
                            event.logicalKey != LogicalKeyboardKey.arrowDown ||
                            entry?.context == null) {
                          return KeyEventResult.ignored;
                        }
                        revealFocus(entry!);
                        return KeyEventResult.handled;
                      },
                      child: _televisionHeader(),
                    ),
                  ),
                Expanded(child: pages),
              ],
            ),
          ),
        ),
      },
    );
  }

  Widget _badged(AppTab tab, Widget icon) => tab == AppTab.settings
      ? _DownloadBadge(downloads: _downloads!, child: icon)
      : icon;

  Widget _televisionHeader() {
    final tabs = Row(
      key: _televisionTabs,
      spacing: 6,
      children: [
        for (final tab in _tabs)
          _TelevisionTab(
            tab: tab,
            selected: tab == _tab,
            focusNode: _tabFocus[tab.index],
            onTap: () => _select(tab),
          ),
      ],
    );
    final store = widget.store;
    if (store.source.isEmpty) {
      return SizedBox(height: 48, child: tabs);
    }
    final source = SourceSite.byId(store.source);
    return SourceBar(
      source: source.name,
      televisionLeading: tabs,
      onSwitchSource: (anchor) => pickSource(anchor, store),
      onOpenSearch: () => openSearch(context, store, source),
      onSearchSubmitted: (query) =>
          openSearch(context, store, source, query: query),
    );
  }

  Widget _wide(Widget pages) {
    final roomy = MediaQuery.sizeOf(context).width >= 840;
    final expanded = roomy && widget.store.sideBarExpanded;
    return Scaffold(
      body: Row(
        children: [
          _SideBar(
            tabs: _tabs,
            selected: _tab,
            expanded: expanded,
            badged: _badged,
            onSelect: _tap,
            onToggle: roomy
                ? () => widget.store.setSideBarExpanded(!expanded)
                : null,
          ),
          Expanded(
            child: RepaintBoundary(
              child: Builder(
                builder: (body) => MediaQuery.removePadding(
                  context: body,
                  removeLeft: true,
                  child: pages,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef _SideMetrics = ({
  double width,
  double inset,
  double top,
  double menuGap,
  double spacing,
  double itemHeight,
  double iconSize,
  double labelSize,
  EdgeInsets labelPadding,
});

_SideMetrics _sideMetrics({required bool desktop, required bool expanded}) =>
    desktop
    ? (
        width: expanded ? 240 : 80,
        inset: 12,
        top: 12,
        menuGap: 8,
        spacing: 4,
        itemHeight: 48,
        iconSize: 22,
        labelSize: 14,
        labelPadding: const EdgeInsets.fromLTRB(17, 0, 16, 0),
      )
    : (
        width: expanded ? 232 : 88,
        inset: 16,
        top: 8,
        menuGap: 12,
        spacing: 4,
        itemHeight: 56,
        iconSize: 24,
        labelSize: 15,
        labelPadding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
      );

class _TabFade extends StatelessWidget {
  const _TabFade({required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: selected ? 1 : 0,
    duration: selected ? Motion.of(context, Motion.medium) : Duration.zero,
    curve: Motion.enter,
    child: child,
  );
}

class _SideBar extends StatefulWidget {
  const _SideBar({
    required this.tabs,
    required this.selected,
    required this.expanded,
    required this.badged,
    required this.onSelect,
    this.onToggle,
  });
  final List<AppTab> tabs;
  final AppTab selected;
  final bool expanded;
  final Widget Function(AppTab tab, Widget icon) badged;
  final ValueChanged<AppTab> onSelect;
  final VoidCallback? onToggle;

  @override
  State<_SideBar> createState() => _SideBarState();
}

class _SideBarState extends State<_SideBar> {
  bool? _desktop;
  bool _roomy = false;

  @override
  Widget build(BuildContext context) {
    final desktop = AppScope.formFactorOf(context) == FormFactor.window;
    final roomy = widget.onToggle != null;
    final animate = _desktop == desktop && _roomy == roomy;
    _desktop = desktop;
    _roomy = roomy;
    final expanded = widget.expanded;
    final onToggle = widget.onToggle;
    final metrics = _sideMetrics(desktop: desktop, expanded: expanded);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        right: false,
        child: AnimatedContainer(
          key: const ValueKey('side-bar'),
          duration: animate
              ? Motion.of(context, expanded ? Motion.long : Motion.medium)
              : Duration.zero,
          curve: expanded ? Motion.enter : Motion.exit,
          width: metrics.width,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              metrics.inset,
              metrics.top,
              metrics.inset,
              12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: metrics.spacing,
              children: [
                Padding(
                  padding: EdgeInsets.only(bottom: metrics.menuGap),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 56,
                      height: 48,
                      child: onToggle == null
                          ? null
                          : Center(
                              child: BarButton(
                                icon: Icons.menu_rounded,
                                tooltip: expanded ? '收起侧栏' : '展开侧栏',
                                onPressed: onToggle,
                              ),
                            ),
                    ),
                  ),
                ),
                _SideTabs(
                  tabs: widget.tabs,
                  selected: widget.selected,
                  expanded: expanded,
                  metrics: metrics,
                  badged: widget.badged,
                  onSelect: widget.onSelect,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 桌面侧栏的导航项容器：移植手机端玻璃底栏的三段动效
/// ① 选中胶囊在各项间上下滑动 + 点击瞬间挤压（x1.15 / y0.85，140ms 撑开 + 420ms 回弹）；
/// ② 图标选中放大到 1.04 弹簧回弹（蜡笔图标重新描绘）；
/// ③ 按下整项缩小到 0.94 + 透明度 0.85。
class _SideTabs extends StatefulWidget {
  const _SideTabs({
    required this.tabs,
    required this.selected,
    required this.expanded,
    required this.metrics,
    required this.badged,
    required this.onSelect,
  });
  final List<AppTab> tabs;
  final AppTab selected;
  final bool expanded;
  final _SideMetrics metrics;
  final Widget Function(AppTab tab, Widget icon) badged;
  final ValueChanged<AppTab> onSelect;

  @override
  State<_SideTabs> createState() => _SideTabsState();
}

class _SideTabsState extends State<_SideTabs>
    with SingleTickerProviderStateMixin {
  static const _capsuleCurve = Cubic(0.32, 0.72, 0, 1);

  /// 胶囊挤压：token 防连点，140ms 撑开 → 420ms 回弹（与手机底栏同参数）。
  late final AnimationController _stretch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final Animation<double> _stretchX = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.15).chain(
        CurveTween(curve: const Interval(0, 0.25, curve: Curves.easeOut)),
      ),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.15, end: 1.0).chain(
        CurveTween(curve: const Interval(0, 1, curve: _capsuleCurve)),
      ),
      weight: 75,
    ),
  ]).animate(_stretch);
  late final Animation<double> _stretchY = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.85).chain(
        CurveTween(curve: const Interval(0, 0.25, curve: Curves.easeOut)),
      ),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.85, end: 1.0).chain(
        CurveTween(curve: const Interval(0, 1, curve: _capsuleCurve)),
      ),
      weight: 75,
    ),
  ]).animate(_stretch);

  @override
  void dispose() {
    _stretch.dispose();
    super.dispose();
  }

  void _pick(AppTab tab) {
    if (tab != widget.selected && !Motion.reduced(context)) {
      _stretch.forward(from: 0);
    }
    widget.onSelect(tab);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final metrics = widget.metrics;
    final index = widget.tabs.indexOf(widget.selected);
    final step = metrics.itemHeight + metrics.spacing;
    final height = widget.tabs.isEmpty
        ? 0.0
        : widget.tabs.length * metrics.itemHeight +
              (widget.tabs.length - 1) * metrics.spacing;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          if (index >= 0)
            AnimatedPositioned(
              left: 0,
              right: 0,
              top: index * step,
              height: metrics.itemHeight,
              duration: Motion.of(context, const Duration(milliseconds: 420)),
              curve: _capsuleCurve,
              child: AnimatedBuilder(
                animation: _stretch,
                builder: (context, pill) => Transform.scale(
                  scaleX: _stretchX.value,
                  scaleY: _stretchY.value,
                  child: pill,
                ),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: colors.secondaryContainer,
                  ),
                ),
              ),
            ),
          Column(
            children: [
              for (final (i, tab) in widget.tabs.indexed) ...[
                if (i > 0) SizedBox(height: metrics.spacing),
                _SideItem(
                  tab: tab,
                  selected: tab == widget.selected,
                  expanded: widget.expanded,
                  metrics: metrics,
                  badged: widget.badged,
                  onTap: () => _pick(tab),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({
    required this.tab,
    required this.selected,
    required this.expanded,
    required this.metrics,
    required this.badged,
    required this.onTap,
  });
  final AppTab tab;
  final bool selected;
  final bool expanded;
  final _SideMetrics metrics;
  final Widget Function(AppTab tab, Widget icon) badged;
  final VoidCallback onTap;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = widget.selected;
    final metrics = widget.metrics;
    final reduced = Motion.reduced(context);
    final color = selected
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;
    // 图标与手机端底栏同款：手绘蜡笔字形，选中重绘 + 弹簧放大到 1.04。
    final icon = widget.badged(
      widget.tab,
      AnimatedScale(
        scale: selected ? 1.04 : 1.0,
        duration: Motion.of(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOutBack,
        child: _CrayonTabIcon(
          glyph: _glyphFor(widget.tab),
          active: selected,
          color: color,
          reduced: reduced,
          size: metrics.iconSize,
        ),
      ),
    );
    final duration = Motion.of(context, Motion.medium);
    final item = AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: Motion.of(context, const Duration(milliseconds: 160)),
      curve: Curves.easeOut,
      child: AnimatedOpacity(
        opacity: _pressed ? 0.85 : 1.0,
        duration: Motion.of(context, const Duration(milliseconds: 160)),
        curve: Curves.easeOut,
        child: Material(
          type: MaterialType.transparency,
          // 必须保留胶囊裁剪：否则 InkWell 的悬停/按压高亮会画成整块方形，
          // 套在选中胶囊外面像多了一个灰方块。
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('nav-${widget.tab.name}'),
            onTap: widget.onTap,
            onHighlightChanged: reduced
                ? null
                : (value) => setState(() => _pressed = value),
            child: SizedBox(
              height: metrics.itemHeight,
              child: Padding(
                padding: EdgeInsets.only(left: metrics.labelPadding.left),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(
                      child: ExcludeSemantics(
                        excluding: !widget.expanded,
                        child: AnimatedOpacity(
                          opacity: widget.expanded ? 1 : 0,
                          alwaysIncludeSemantics: true,
                          duration: Motion.of(context, Motion.short),
                          curve: widget.expanded
                              ? const Interval(0.4, 1, curve: Motion.enter)
                              : Motion.exit,
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: Motion.standard,
                            style: theme.textTheme.titleSmall!.copyWith(
                              fontSize: metrics.labelSize,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: color,
                            ),
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: metrics.labelPadding.right,
                              ),
                              child: Text(
                                widget.tab.label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      child: FocusRing(
        radius: metrics.itemHeight / 2,
        child: widget.expanded
            ? item
            : Tooltip(message: widget.tab.label, child: item),
      ),
    );
  }
}

/// 爱短剧同款玻璃胶囊底栏。
/// 相比 Material NavigationBar 额外提供三段动效：
/// ① 选中胶囊在各项间滑动 + 点击瞬间挤压（x1.15 / y0.85，140ms 撑开 + 420ms 回弹）；
/// ② 图标选中放大到 1.04，用弹簧曲线回弹（spring 0.30 / damping 0.68）；
/// ③ 按下整项缩小到 0.94 + 透明度 0.85。
/// 角标、无障碍、减少动画、电视降频全部沿用项目既有体系。
class _GlassBottomBar extends StatefulWidget {
  const _GlassBottomBar({
    required this.tabs,
    required this.selected,
    required this.badged,
    required this.onTap,
  });

  final List<AppTab> tabs;
  final AppTab selected;
  final Widget Function(AppTab tab, Widget icon) badged;
  final ValueChanged<AppTab> onTap;

  @override
  State<_GlassBottomBar> createState() => _GlassBottomBarState();
}

class _GlassBottomBarState extends State<_GlassBottomBar>
    with SingleTickerProviderStateMixin {
  static const _capsuleCurve = Cubic(0.32, 0.72, 0, 1);
  /// 弹簧回弹近似 spring(response: 0.30, dampingFraction: 0.68)。
  static const _iconCurve = Curves.easeOutBack;

  /// 胶囊挤压：token 防连点，140ms 撑开 → 420ms 回弹。
  late final AnimationController _stretch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final Animation<double> _stretchX = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.15).chain(
        CurveTween(curve: const Interval(0, 0.25, curve: Curves.easeOut)),
      ),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.15, end: 1.0).chain(
        CurveTween(curve: const Interval(0, 1, curve: _capsuleCurve)),
      ),
      weight: 75,
    ),
  ]).animate(_stretch);
  late final Animation<double> _stretchY = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.85).chain(
        CurveTween(curve: const Interval(0, 0.25, curve: Curves.easeOut)),
      ),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.85, end: 1.0).chain(
        CurveTween(curve: const Interval(0, 1, curve: _capsuleCurve)),
      ),
      weight: 75,
    ),
  ]).animate(_stretch);

  @override
  void dispose() {
    _stretch.dispose();
    super.dispose();
  }

  void _pick(AppTab tab) {
    if (tab != widget.selected && !Motion.reduced(context)) {
      _stretch.forward(from: 0);
    }
    widget.onTap(tab);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final reduced = Motion.reduced(context);
    final index = widget.tabs.indexOf(widget.selected);
    final count = widget.tabs.length;

    // 玻璃胶囊：不再叠加 22pt 下沉（会把 64pt 胶囊底部顶出屏幕、只显示一半）。
    // 自定义 Container 不自带 safe area，Scaffold.bottomNavigationBar 也不补。
    // 底部留 24pt：旧版「通栏 NavigationBar + 22pt 下沉」实测文字底到小白条约
    // 30pt；新胶囊内文字底距胶囊底约 13.5pt、小白条顶距屏幕底约 8pt，
    // 故 13.5 + 24 - 8 ≈ 29.5pt，回到旧版同款间距（贴近但不压住小白条）。
    return Stack(
      children: [
        // 底栏中线以下铺实色遮罩（对齐爱短剧）：内容滚到这里就被盖住，
        // 不再从胶囊下半部透出来，玻璃背后只剩干净的软件底色。
        // 高度 = 胶囊底距屏幕底 24 + 半个胶囊高 32 = 56，正好落在胶囊中线。
        // 盖在页面内容之上、胶囊之下，所以胶囊上半部仍能透出滚动的封面。
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 56,
          child: IgnorePointer(
            child: ColoredBox(color: colors.surface),
          ),
        ),
        Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: DecoratedBox(
        // 阴影必须画在 ClipRRect 之外：上一版留在里面，被圆角裁掉，等于没阴影。
        decoration: BoxDecoration(
          // 爱短剧源码 :291 `.ymDockSurface(Capsule(style: .continuous))` —— 底栏外框是
          // 纯胶囊，半径 = 高度/2 = 64/2 = 32。之前用 28 是圆角矩形（28 < 32），
          // 与内部半圆的指示器永远不可能同心，这就是“弧度对不上”的根。
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            // 贴地短阴影：压住下沿，玻璃才有厚度而不是飘在画面上。
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = count == 0 ? 0.0 : constraints.maxWidth / count;
              return Container(
                height: 64,
                child: Stack(
                  children: [
                    // ① 压暗层：暖调深色(0x1C1815) 38%。
                    // 上一版直接铺 13% 纯白，等于给背后画面蒙一层白雾 → 泛白、发灰、
                    // 像脏玻璃。iOS 玻璃的做法相反：先压暗，让原画面的色彩透出来。
                    Positioned.fill(
                      child: ColoredBox(
                        color: dark
                            ? const Color(0xFF1C1815).withValues(alpha: 0.38)
                            : const Color(0xFFFBF9F5).withValues(alpha: 0.90),
                      ),
                    ),
                    // ② 受光层：只有顶部有光，45% 处衰减到 0，底部再轻微压暗。
                    // 均匀铺白就是发灰的根源；玻璃的亮只在边缘。
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: dark
                                ? [
                                    Colors.white.withValues(alpha: 0.09),
                                    Colors.white.withValues(alpha: 0.0),
                                    Colors.black.withValues(alpha: 0.07),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.50),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                            stops: dark
                                ? const [0.0, 0.45, 1.0]
                                : const [0.0, 1.0],
                          ),
                        ),
                      ),
                    ),
                    // ③ 顶部内高光：玻璃被光照到的边缘反光，但改成横向渐隐的柔光。
                    // 原来是整条 0.8pt 白色 0.16 的硬线：首页背后是明亮海报时刚好，
                    // 可切到纯黑背景（历史页）时胶囊主体几乎全黑，只剩这条硬线，
                    // 看着就是一道突兀的白光横条——硬线的亮度不随背景变化，属设计缺陷。
                    // 现在两端 20% 内淡出到 0、峰值降到 0.09，黑背景下自然消隐。
                    if (dark)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: Container(
                          height: 1,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.0),
                                Colors.white.withValues(alpha: 0.09),
                                Colors.white.withValues(alpha: 0.09),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                              stops: const [0.0, 0.2, 0.8, 1.0],
                            ),
                          ),
                        ),
                      ),
                      // 滑动胶囊指示器：matchedGeometryEffect 的 Flutter 等价实现，
                      // 用 LayoutBuilder 的真实像素宽度精确定位，避免按比例位移带来的偏差。
                      AnimatedPositioned(
                        left: index * itemWidth,
                        top: 7,
                        bottom: 7,
                        width: itemWidth,
                        duration:
                            Motion.of(context, const Duration(milliseconds: 420)),
                        curve: _capsuleCurve,
                        child: AnimatedBuilder(
                          animation: _stretch,
                          builder: (context, pill) => Transform.scale(
                            scaleX: _stretchX.value,
                            scaleY: _stretchY.value,
                            child: pill,
                          ),
                          child: Container(
                            // 爱短剧 :369 选中指示器同样用 `Capsule()`，半径 = 半高。
                            // 外框 r32 @ h64，内框 r25 @ h50（上下留白 7），左右留白也 7：
                            // 外框圆心 (32,32)，内框圆心 (7+25, 7+25) = (32,32) ——
                            // 严格同心，两圈弧处处等距 7pt，与爱短剧完全同构。
                            margin: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: ShapeDecoration(
                              shape: const StadiumBorder(),
                              color: dark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.black.withValues(alpha: 0.08),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final tab in widget.tabs)
                            Expanded(
                              child: _GlassBottomItem(
                                tab: tab,
                                selected: tab == widget.selected,
                                badged: widget.badged,
                                reduced: reduced,
                                onTap: () => _pick(tab),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
              );
            },
          ),
        ),
        ),
      ),
      ),
      ],
    );
  }
}

/// 爱短剧 YMTabGlyph 手绘蜡笔字形（1:1 搬运）：归一化 0..1 坐标后按 size 缩放。
/// 描边风格 + 选中时 trim 描绘动画由 [_CrayonIconPainter] / [_CrayonTabIcon] 负责。
enum _CrayonGlyph { discover, tvbox, follow, tune, profile }

Path _crayonPath(_CrayonGlyph glyph, double s) {
  Path p = Path();
  // 所有点位按 0..1 书写，末尾统一乘 s。
  void seg(List<(double, double)> pts, [bool close = false]) {
    p.moveTo(pts.first.$1 * s, pts.first.$2 * s);
    for (final pt in pts.skip(1)) {
      p.lineTo(pt.$1 * s, pt.$2 * s);
    }
    if (close) p.close();
  }

  switch (glyph) {
    case _CrayonGlyph.discover:
      // 四宫格圆角方块（爱短剧 discover）。
      const r = 0.08;
      for (final (x, y) in [(0.16, 0.16), (0.56, 0.16), (0.16, 0.56), (0.56, 0.56)]) {
        p.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x * s, y * s, 0.28 * s, 0.28 * s),
            Radius.circular(r * s),
          ),
        );
      }
      break;
    case _CrayonGlyph.tvbox:
      // 兔子耳朵天线 + 圆角电视 + 播放三角（爱短剧 tvbox）。
      seg([(0.34, 0.14), (0.50, 0.30)]);
      seg([(0.66, 0.14), (0.50, 0.30)]);
      p.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.14 * s, 0.30 * s, 0.72 * s, 0.54 * s),
          Radius.circular(0.14 * s),
        ),
      );
      seg([(0.44, 0.47), (0.62, 0.57), (0.44, 0.67)], true);
      break;
    case _CrayonGlyph.follow:
      // 蜡笔书签：竖长轮廓 + 底部 V 形缺口（对应追剧的收藏语义）。
      seg([
        (0.28, 0.16),
        (0.72, 0.16),
        (0.72, 0.86),
        (0.50, 0.66),
        (0.28, 0.86),
      ], true);
      break;
    case _CrayonGlyph.tune:
      // 滑块设置（对应小果 Icons.tune_rounded）：三条横线 + 滑珠。
      for (final (y, x) in [(0.28, 0.62), (0.50, 0.36), (0.72, 0.70)]) {
        seg([(0.12, y), (0.88, y)]);
        p.addOval(Rect.fromLTWH((x - 0.07) * s, (y - 0.07) * s, 0.14 * s, 0.14 * s));
      }
      break;
    case _CrayonGlyph.profile:
      p.addOval(Rect.fromLTWH(0.32 * s, 0.13 * s, 0.36 * s, 0.36 * s));
      p.moveTo(0.16 * s, 0.87 * s);
      p.quadraticBezierTo(0.50 * s, 0.49 * s, 0.84 * s, 0.87 * s);
      break;
  }
  return p;
}

/// 蜡笔双笔描边绘制器：底层浅色偏移 0.65/0.7，上层主色。
/// [progress] 为 trim 描绘进度（0..1），选中时从 0.08 画到 1。
class _CrayonIconPainter extends CustomPainter {
  const _CrayonIconPainter({
    required this.glyph,
    required this.progress,
    required this.active,
    required this.color,
  });

  final _CrayonGlyph glyph;
  final double progress;
  final bool active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _crayonPath(glyph, size.width);
    final lw = active ? 1.85 : 1.55;
    final metrics = path.computeMetrics();
    double total = 0;
    for (final m in metrics) {
      total += m.length;
    }
    final target = total * progress;

    // trim(from: 0, to: progress)：按子路径顺序截取前 target 长度。
    final trimmed = Path();
    double consumed = 0;
    for (final m in path.computeMetrics()) {
      if (consumed >= target) break;
      final take = (target - consumed).clamp(0.0, m.length);
      trimmed.addPath(m.extractPath(0, take), Offset.zero);
      consumed += take;
    }

    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(0.65, 0.7);
    canvas.drawPath(
      trimmed,
      base
        ..color = color.withValues(alpha: 0.32)
        ..strokeWidth = lw * 0.82,
    );
    canvas.restore();
    canvas.drawPath(
      trimmed,
      base
        ..color = color
        ..strokeWidth = lw,
    );
  }

  @override
  bool shouldRepaint(covariant _CrayonIconPainter old) =>
      old.progress != progress ||
      old.active != active ||
      old.color != color ||
      old.glyph != glyph;
}

/// 爱短剧 YMTabIcon：选中切换时重新描绘（trim 0.08→1，380ms easeOut）
/// + scale 1→1.04 弹簧回弹（spring 0.30 / 0.68）。
class _CrayonTabIcon extends StatefulWidget {
  const _CrayonTabIcon({
    required this.glyph,
    required this.active,
    required this.color,
    required this.reduced,
    this.size = 21,
  });

  final _CrayonGlyph glyph;
  final bool active;
  final Color color;
  final bool reduced;
  final double size;

  @override
  State<_CrayonTabIcon> createState() => _CrayonTabIconState();
}

class _CrayonTabIconState extends State<_CrayonTabIcon>
    with SingleTickerProviderStateMixin {
  // 初值为 1（完成态）：App 冷启动不重画，只有 active 真正翻转时才描绘。
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1.0,
  );

  // 爱短剧 withAnimation(.easeOut(duration: 0.38)) { drawn = 1 }。
  // Tween(0.08→1) 保证起笔正好是 8%（直接用 CurvedAnimation 会变成 easeOut(0.08)≈0.15）。
  late final Animation<double> _drawn = Tween<double>(begin: 0.08, end: 1.0).animate(
    CurvedAnimation(parent: _draw, curve: Curves.easeOut),
  );

  @override
  void didUpdateWidget(covariant _CrayonTabIcon old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      if (widget.reduced) {
        _draw.value = 1;
      } else {
        _draw.value = 0.08;
        unawaited(_draw.forward());
      }
    } else {
      _draw.value = 1;
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
        scale: widget.active ? 1.04 : 1.0,
        duration: Motion.of(context, const Duration(milliseconds: 300)),
        curve: _GlassBottomBarState._iconCurve,
        child: AnimatedBuilder(
          animation: _drawn,
          builder: (context, _) => CustomPaint(
            size: Size.square(widget.size),
            painter: _CrayonIconPainter(
              glyph: widget.glyph,
              progress: _drawn.value,
              active: widget.active,
              color: widget.color,
            ),
          ),
        ),
      );
}

_CrayonGlyph _glyphFor(AppTab tab) => switch (tab) {
      AppTab.explore => _CrayonGlyph.discover,
      AppTab.live => _CrayonGlyph.tvbox,
      AppTab.follow => _CrayonGlyph.follow,
      AppTab.settings => _CrayonGlyph.tune,
    };

class _GlassBottomItem extends StatefulWidget {
  const _GlassBottomItem({
    required this.tab,
    required this.selected,
    required this.badged,
    required this.reduced,
    required this.onTap,
  });

  final AppTab tab;
  final bool selected;
  final Widget Function(AppTab tab, Widget icon) badged;
  final bool reduced;
  final VoidCallback onTap;

  @override
  State<_GlassBottomItem> createState() => _GlassBottomItemState();
}

class _GlassBottomItemState extends State<_GlassBottomItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = widget.selected;
    final color = selected ? colors.onSurface : colors.onSurfaceVariant;
    final label = theme.textTheme.labelSmall?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: color,
        ) ??
        TextStyle(color: color, fontSize: 11);

    // 爱短剧 YMTabIcon 手绘蜡笔字形：选中时重新描绘 + 1.04 弹簧放大。
    final icon = widget.badged(
      widget.tab,
      _CrayonTabIcon(
        glyph: _glyphFor(widget.tab),
        active: selected,
        color: color,
        reduced: widget.reduced,
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey('nav-${widget.tab.name}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.reduced ? null : (_) => setState(() => _pressed = true),
        onTapUp: widget.reduced
            ? null
            : (_) => setState(() => _pressed = false),
        onTapCancel: widget.reduced
            ? null
            : () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1.0,
          duration: Motion.of(context, const Duration(milliseconds: 160)),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: _pressed ? 0.85 : 1.0,
            duration: Motion.of(context, const Duration(milliseconds: 160)),
            curve: Curves.easeOut,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                icon,
                AnimatedDefaultTextStyle(
                  duration: Motion.of(context, Motion.short),
                  curve: Motion.standard,
                  style: label,
                  child: Text(widget.tab.label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DownloadBadge extends StatelessWidget {
  const _DownloadBadge({required this.downloads, required this.child});
  final DownloadOverview downloads;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: downloads,
    builder: (context, child) {
      final count = downloads.active;
      return Badge(
        isLabelVisible: count > 0,
        label: ToggleIconSwitcher(
          child: Text(
            count > 99 ? '99+' : '$count',
            key: ValueKey(count > 99 ? 100 : count),
          ),
        ),
        child: child,
      );
    },
    child: child,
  );
}

class _TelevisionTab extends StatelessWidget {
  const _TelevisionTab({
    required this.tab,
    required this.selected,
    required this.focusNode,
    required this.onTap,
  });
  final AppTab tab;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      child: FocusPill(
        focusNode: focusNode,
        selected: selected,
        textStyle: theme.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        child: InkWell(
          key: ValueKey('nav-${tab.name}'),
          focusNode: focusNode,
          autofocus: tab == AppTab.explore,
          focusColor: Colors.transparent,
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            child: Text(tab.label),
          ),
        ),
      ),
    );
  }
}
