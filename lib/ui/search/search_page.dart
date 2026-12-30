import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_device.dart';
import '../../catalog_filter.dart';
import '../../core_bridge.dart';
import '../../drama_feed.dart';
import '../../local_store.dart';
import '../../models.dart';
import '../../source_catalog.dart';
import '../../verify_repair.dart';
import '../app_scope.dart';
import '../detail/detail_page.dart';
import '../shell/app_shell.dart';
import '../theme/motion.dart';
import '../widgets/glass_app_bar.dart';
import '../widgets/drama_grid.dart';
import '../widgets/follow_button.dart';
import '../widgets/focus_ring.dart';
import '../widgets/catalog_filter_sheet.dart';
import '../widgets/catalog_filter_widgets.dart';
import '../widgets/motion/motion_widgets.dart';
import '../widgets/search_field.dart';
import '../widgets/status_view.dart';
import '../../haptics.dart';
import '../widgets/app_snack_bar.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.store,
    required this.source,
    this.query = '',
  });
  final LocalStore store;
  final SourceSite source;
  final String query;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _controller = TextEditingController(text: widget.query);
  final _focus = FocusNode();
  late AppRepository _repository;
  late SourceCatalog _catalog;
  DramaFeed? _results;
  String _submitted = '';
  List<String> _suggestions = const [];
  Timer? _debounce;
  int _suggestion = 0;
  final _shownSuggestions = <Object>{};
  bool _ready = false;
  bool _verifying = false;
  CatalogFilter _filter = CatalogFilter.none;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _repository = AppScope.of(context).repository;
    _catalog = SourceCatalog(_repository, widget.source);
    if (widget.query.trim().isNotEmpty) _submit(widget.query);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _suggestion++;
    unawaited(_repository.cancelSuggestions());
    _results?.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _forget(String query) {
    unawaited(Haptics.tick());
    unawaited(widget.store.forgetSearch(query).catchError((Object _) {}));
  }

  void _submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    _controller.text = query;
    _focus.unfocus();
    _debounce?.cancel();
    _suggestion++;
    unawaited(widget.store.rememberSearch(query).catchError((Object _) {}));
    _results?.dispose();
    final results = _results = DramaFeed(
      load: (page, _) => _catalog.search(query, page: page),
    );
    results.setFilter(_filter);
    results.addListener(() => setState(() {}));
    unawaited(results.reload());
    setState(() {
      _submitted = query;
      _suggestions = const [];
    });
  }

  /// 搜索同样可能是站点在挑战：搜索这次请求的 URL 从没被验证过的 WebView 抓过，
  /// Go 的 TLS 指纹过不去就是 403。和发现页一套流程：过验证 → 补抓 → 重试。
  Future<void> _verify() async {
    final results = _results;
    if (results == null || _verifying) return;
    final baseUrl = verifyBaseUrl(widget.source, results.error);
    final host = Uri.tryParse(baseUrl)?.host ?? '';
    if (baseUrl.isEmpty || host.isEmpty) return;
    setState(() => _verifying = true);
    try {
      // 和详情页一致：验证时打开「被拦下的那个 URL」而不是站点首页。
      // 91porn 首页只有年龄确认、不触发 Cloudflare，打开它拿不到通行凭据。
      final blocked = await _repository.blockedUrl(host);
      final verifyUrl = blocked.isNotEmpty ? blocked : baseUrl;
      final solved = await AppDevice.solveChallenge(verifyUrl, host);
      if (!mounted) return;
      if (solved == null) {
        _tell('没有拿到通行 cookie，可以再点一次「去验证」');
        return;
      }
      final pending = await _repository.pendingWebPages();
      // blocked 上面已取过，这里直接复用。
      final urls = [
        ...pending,
        if (blocked.isNotEmpty && !pending.contains(blocked)) blocked,
      ];
      await _repository.saveChallenge(
        host,
        solved.cookie,
        userAgent: solved.userAgent,
      );
      if (!mounted) return;
      await primeVerifyPages(_repository, urls, host);
      if (!mounted) return;
      await results.reload(force: true);
      for (var round = 0; round < 2 && results.error.isNotEmpty; round++) {
        if (!mounted) return;
        if (!await primePendingAfterFailure(_repository, host)) break;
        if (!mounted) return;
        await results.reload(force: true);
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _tell(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      appSnackBar(context,
        duration: const Duration(milliseconds: 1800),
        content: Text(text),
      ),
    );
  }

  void _changed(String text) {
    _debounce?.cancel();
    final query = text.trim();
    final generation = ++_suggestion;
    if (query.isEmpty) {
      // 清空搜索词：撤销上一次结果，立刻回到「最近搜索」，
      // 让其他历史词自动出现可直接点选（不必退出再进搜索页）。
      _results?.dispose();
      _results = null;
      _submitted = '';
      _verifying = false;
      _filter = CatalogFilter.none;
      setState(() => _suggestions = const []);
      return;
    }
    if (!widget.source.searchSuggestions) {
      setState(() => _suggestions = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final items = await _repository.suggestions(widget.source.id, query);
        if (mounted && generation == _suggestion) {
          setState(() => _suggestions = items);
        }
      } catch (_) {}
    });
  }

  void _clear() {
    _controller.clear();
    _changed('');
    _focus.requestFocus();
  }

  void _open(Drama drama) => openPage<void>(
    context,
    (_) => DetailPage(store: widget.store, drama: drama),
  );

  void _applyFilter(CatalogFilter filter) {
    setState(() => _filter = filter);
    _results?.setFilter(filter);
  }

  /// 打开「排序与筛选」面板（搜索框右侧圆钮）。
  Future<void> _openFilter() async {
    final results = _results;
    if (results == null) return;
    final raw = results.rawItems;
    final viewsAvailable = raw.any((drama) => parseMetric(drama.views) != null);
    final applied = await showCatalogFilterSheet(
      context: context,
      initial: _filter,
      viewsAvailable: viewsAvailable,
      countOf: (filter) => filter.countFor(results.rawItems),
    );
    if (applied == null || !mounted) return;
    _applyFilter(applied);
  }

  @override
  Widget build(BuildContext context) {
    final field = SearchField(
      hint: '在 ${widget.source.name} 中搜索',
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.query.isEmpty,
      onChanged: _changed,
      onClear: _clear,
      onSubmitted: _submit,
      letterKeyboard: widget.store.televisionKeyboard,
      matches: widget.source.searchSuggestions
          ? (query) => _repository.suggestions(widget.source.id, query)
          : null,
    );
    if (AppScope.of(context).television) {
      return Scaffold(
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                televisionInset,
                27,
                televisionInset,
                0,
              ),
              child: field,
            ),
            Expanded(child: FadeSwitcher(child: _body(context))),
          ],
        ),
      );
    }
    final canFilter = _results != null && _submitted.isNotEmpty;
    final theme = Theme.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      // 浮动的 44 圆形 chrome 返回钮，无整条磨砂底板。
      appBar: glassAppBar(titleSpacing: 0),
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: kToolbarHeight),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('搜索', style: theme.textTheme.headlineLarge),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '在 ${widget.source.name} 中搜索',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canFilter) ...[
                    const SizedBox(width: 12),
                    CatalogFilterButton(onPressed: _openFilter),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: field,
            ),
            Expanded(child: FadeSwitcher(child: _body(context))),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final television = AppScope.of(context).television;
    final inset = television
        ? televisionInset
        : AppScope.formFactorOf(context) == FormFactor.phone
        ? 16.0
        : 24.0;
    if (_suggestions.isNotEmpty && _controller.text.trim() != _submitted) {
      return ListView(
        key: const ValueKey('suggest'),
        padding: television
            ? const EdgeInsets.fromLTRB(televisionInset, 8, televisionInset, 27)
            : const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final (index, item) in _suggestions.indexed)
            EnterOnce(
              key: ValueKey(index),
              id: item,
              played: _shownSuggestions,
              index: index,
              child: TileFocus(
                builder: (focusNode) => ListTile(
                  focusNode: focusNode,
                  leading: const Icon(Icons.search_rounded),
                  title: Text(item),
                  onTap: () => _submit(item),
                ),
              ),
            ),
        ],
      );
    }
    final results = _results;
    if (results == null) {
      return KeyedSubtree(
        key: const ValueKey('recent'),
        child: _recent(context),
      );
    }
    if (results.items.isEmpty) {
      if (results.loading) {
        return const StatusView.loading(
          key: ValueKey('loading'),
          title: '正在搜索',
        );
      }
      if (results.error.isNotEmpty) {
        final needsVerify =
            verifyBaseUrl(widget.source, results.error).isNotEmpty &&
            needsBrowserVerify(results.error);
        final message = needsVerify
            ? '${results.error}\n点「去验证」在应用内完成一次验证，通过后会自动重试。'
            : results.error;
        return StatusView(
          key: const ValueKey('error'),
          title: '搜索失败',
          message: message,
          // 与发现页 / 详情页一致：把「N 秒后重试」做成真的倒计时，到 0 自动重试。
          messageChild: RetryCountdown(
            text: message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onExpired: () => results.reload(force: true),
          ),
          icon: Icons.cloud_off_rounded,
          action: needsVerify ? (_verifying ? '验证中…' : '去验证') : '重试',
          onAction: needsVerify
              ? (_verifying ? null : () => unawaited(_verify()))
              : () => results.reload(force: true),
        );
      }
      if (_filter.isActive && results.rawCount > 0) {
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 8, inset, 0),
              child: CatalogFilterChipsBar(
                filter: _filter,
                rawCount: results.rawCount,
                shownCount: 0,
                onChanged: _applyFilter,
              ),
            ),
            Expanded(
              child: StatusView(
                key: const ValueKey('filter-empty'),
                title: '没有符合条件的结果',
                message: '已加载 ${results.rawCount} 条，换个条件或重置筛选',
                icon: Icons.filter_alt_off_rounded,
                action: '重置筛选',
                onAction: () => _applyFilter(CatalogFilter.none),
              ),
            ),
          ],
        );
      }
      return StatusView(
        key: const ValueKey('empty'),
        title: '没有找到「$_submitted」',
        message: '换个关键词试试',
        icon: Icons.search_off_rounded,
      );
    }
    return LayoutBuilder(
      key: ValueKey(('results', _submitted)),
      builder: (context, constraints) => AutoLoadMore(
        feed: results,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: AnimatedSize(
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.enter,
                  alignment: Alignment.topCenter,
                  child: CatalogFilterChipsBar(
                    filter: _filter,
                    rawCount: results.rawCount,
                    shownCount: results.items.length,
                    onChanged: _applyFilter,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                inset,
                television ? 16 : 8,
                inset,
                0,
              ),
              sliver: DramaSliverGrid(
                width: constraints.maxWidth - inset * 2,
                items: results.items,
                autofocus: television,
                heroScope: 'drama',
                onOpen: _open,
                onMore: (drama) => quickFollow(context, widget.store, drama),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                inset,
                8,
                inset,
                television ? 27 : 16,
              ),
              sliver: SliverToBoxAdapter(child: FeedFooter(feed: results)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recent(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final recent = widget.store.recentSearches;
      return FadeSwitcher(child: _recentContent(context, recent));
    },
  );

  Widget _recentContent(BuildContext context, List<String> recent) {
    if (recent.isEmpty) {
      return StatusView(
        key: const ValueKey('empty'),
        title: '在 ${widget.source.name} 中搜索',
        message: '输入剧名或关键词',
        icon: Icons.search_rounded,
      );
    }
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // 照搬 dsh-Go 设置搜索「常用词」胶囊（CapsuleChoiceChip）：
    // 白 7% 底、无描边、无阴影、零模糊、13/600；分区眉题用 12/600 字距 0.8。
    final chipFill = dark
        ? Colors.white.withValues(alpha: 0.07)
        : theme.colorScheme.onSurface.withValues(alpha: 0.05);
    return ListView(
      key: const ValueKey('recent'),
      padding: AppScope.of(context).television
          ? const EdgeInsets.fromLTRB(televisionInset, 8, televisionInset, 27)
          : const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  '最近搜索',
                  style: theme.textTheme.labelMedium?.copyWith(
                    letterSpacing: 0.8,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            FocusRing(
              radius: 999,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  textStyle: theme.textTheme.labelMedium,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(44, 34),
                ),
                onPressed: () => widget.store.clearRecentSearches().catchError(
                  (Object _) {},
                ),
                child: const Text('清空'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.enter,
          alignment: Alignment.topLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final query in recent)
                FocusRing(
                  radius: 999,
                  child: GestureDetector(
                    onLongPress: () => _forget(query),
                    onSecondaryTap: () => _forget(query),
                    child: Material(
                      color: Colors.transparent,
                      shape: const StadiumBorder(),
                      child: InkWell(
                        onTap: () => _submit(query),
                        customBorder: const StadiumBorder(),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: ShapeDecoration(
                            color: chipFill,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            query,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
