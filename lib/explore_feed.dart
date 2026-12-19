import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'catalog_filter.dart';
import 'core_bridge.dart';
import 'drama_feed.dart';
import 'local_store.dart';
import 'models.dart';
import 'ranking_models.dart';
import 'source_catalog.dart';
import 'haptics.dart';

const recommendTab = CatalogCategory('app:recommend', '推荐');

CatalogCategory rankingTab(RankingBoard board) =>
    CatalogCategory('app:rank:${board.id}', board.name);

class ExploreFeed extends ChangeNotifier {
  ExploreFeed(this.repository, this.store) {
    store.addListener(_storeChanged);
    repository.catalogUpdates.addListener(_metadataChanged);
    _open();
  }
  final AppRepository repository;
  final LocalStore store;
  SourceCatalog? _catalog;
  CatalogCategory _tab = CatalogCategory.all;
  DramaFeed? _feed;
  Map<String, int> _ranks = const {};
  final _feeds = <String, DramaFeed>{};
  final _rankings = <String, Map<String, int>>{};
  CatalogFilter _filter = CatalogFilter.none;
  bool _disposed = false;
  // 用户主动下拉/点刷新进行中：分类栏进度条靠它亮，且只认这一次前台刷新，
  // 不被后台分批刷新其他分类的 _refreshOtherFeeds 拖长。
  bool _userRefreshing = false;

  SourceSite? get source => _catalog?.source;
  DramaFeed? get feed => _feed;
  CatalogCategory get tab => _tab;
  bool get recommending => _tab.id == recommendTab.id;

  /// 首页/分类页共享的排序筛选条件（每个站源一份，存在 ExploreFeed 上）。
  CatalogFilter get filter => _filter;

  void setFilter(CatalogFilter value) {
    _filter = value;
    for (final feed in _feeds.values) {
      feed.setFilter(value);
    }
    _notify();
  }

  /// 任一分类页正在加载（含切站源时的全量重建、下拉刷新、翻到未加载页）。
  /// 分类栏刷新进度条绑这个，切站源时也能看到缓冲条，与上游一致。
  /// 是否该显示分类栏加载条：
  /// - 首屏/切源：还没内容时才亮，内容一出立即收，避免进度条空跑；
  /// - 用户下拉刷新：只认这一次前台刷新，即便有内容也亮。
  bool get anyLoading =>
      _userRefreshing ||
      _feeds.values.any((feed) => feed.loading && feed.items.isEmpty);

  List<CatalogCategory> get tabs {
    final catalog = _catalog;
    if (catalog == null) return const [];
    final [all, ...genres] = catalog.categories;
    return [
      if (catalog.recommends) recommendTab,
      all,
      for (final board in catalog.boards) rankingTab(board),
      ...genres,
    ];
  }

  int? rankOf(Drama drama) => _ranks[drama.id];

  /// 真 PageView 用：按 tab id 只读地取该分类自己的数据，不改动当前选中项。
  /// 每个分类页据此独立构建内容，相邻两页才能同时贴在屏内。
  DramaFeed? feedFor(String id) => _feeds[id];

  /// 该 tab 的榜单名次表（未加载过时为空）。
  Map<String, int> ranksFor(String id) => _rankings[id] ?? const {};

  /// 该 tab 是否走「推荐 + 顶部大海报」布局。
  bool recommendingFor(String id) => id == recommendTab.id;

  /// 指定 tab 是否处于「有续看、因而不出大海报」的状态。
  bool hasResumeFor(String id) {
    final source = this.source;
    if (source == null || id != tabs.firstOrNull?.id) return false;
    return store.history.any((entry) => entry.drama.source == source.id);
  }

  /// 指定 tab 的大海报主角（推荐且无续看时的第一条）。
  Drama? featuredFor(String id) {
    if (!recommendingFor(id) || hasResumeFor(id)) return null;
    return _feeds[id]?.items.firstOrNull;
  }

  /// 指定 tab 的网格条目（有大海报时跳过第一条）。
  List<Drama> itemsFor(String id) {
    final items = _feeds[id]?.items ?? const <Drama>[];
    return featuredFor(id) == null ? items : items.skip(1).toList();
  }

  /// 确保某 tab 的 feed 已建立并开始加载，但不切换当前选中项。
  /// PageView 会预构建相邻页，这些页可能从未被点开过，需要先触发加载。
  void ensureFeed(String id) {
    final catalog = _catalog;
    if (catalog == null || _feeds.containsKey(id)) return;
    final tab = tabs.where((tab) => tab.id == id).firstOrNull;
    if (tab == null) return;
    final ranks = _rankings[id] = <String, int>{};
    final feed = _feeds[id] = _createFeed(catalog, tab, ranks);
    unawaited(feed.reload());
  }

  DramaFeed _createFeed(
    SourceCatalog catalog,
    CatalogCategory tab,
    Map<String, int> ranks,
  ) {
    final board = catalog.boards
        .where((board) => rankingTab(board).id == tab.id)
        .firstOrNull;
    final feed = tab.id == recommendTab.id
        ? DramaFeed(
            cumulative: true,
            load: (page, force) =>
                _saved(catalog.recommendations(more: page > 1, force: force)),
          )
        : board != null
        ? DramaFeed(
            load: (page, force) =>
                _saved(_ranking(catalog, board, ranks, page, force)),
          )
        : DramaFeed(
            cached: () => catalog.cached(tab),
            load: (page, force) =>
                _saved(catalog.fetch(tab, page: page, force: force)),
          );
    feed.setFilter(_filter);
    feed.addListener(_notify);
    return feed;
  }

  WatchEntry? get resume {
    final source = this.source;
    if (source == null || _tab.id != tabs.first.id) return null;
    return store.history
        .where((entry) => entry.drama.source == source.id)
        .firstOrNull;
  }

  Drama? get featured =>
      recommending && resume == null ? _feed?.items.firstOrNull : null;

  List<Drama> get items {
    final items = _feed?.items ?? const <Drama>[];
    return featured == null ? items : items.skip(1).toList();
  }

  void select(String id) {
    if (id == _tab.id) return;
    final tab = tabs.where((tab) => tab.id == id).firstOrNull;
    if (tab != null) _select(tab);
  }

  Future<void> refresh() async {
    // 下拉刷新 / 刷新按钮 / 重复点 tab 触发的刷新，统一给一次轻震反馈。
    unawaited(Haptics.tick());
    // 先点亮标记再判断 catalog：源还没就绪（catalog 为 null）时也要有一段
    // 进度条反馈。以前这句写在 true 之前，catalog 为 null 就直接 return，
    // 下拉「完全没有任何反应」——比空转更让人以为卡死了。
    _userRefreshing = true;
    _notify();
    try {
      final catalog = _catalog;
      if (catalog == null) return;
      if (catalog.categories.length == 1) {
        unawaited(_loadCategories(catalog, force: true));
      }
      final current = _feed;
      // 先刷当前正在看的分类，再后台补其他分类。以前两件事同时并发，
      // 同一站点的请求会互相 cancel（repository 的后发取消先发），
      // 当前页请求被打断 → 进度条一闪就没、内容还没刷新。
      final watch = Stopwatch()..start();
      await current?.reload(force: true);
      // 保底 900ms（只补不足的部分，不额外拖延）：源命中缓存几十毫秒就返回时，
      // 进度条也要完整走一段，否则肉眼等于「下拉没进度条」。
      final left = const Duration(milliseconds: 900) - watch.elapsed;
      if (left > Duration.zero) await Future<void>.delayed(left);
      if (!_disposed && catalog == _catalog) {
        // 一次刷新覆盖所有已加载分类：过去只刷当前 tab，切到子分类仍是
        // 15 分钟前的旧内容，逼着用户每个分类各自再刷一遍。
        unawaited(_refreshOtherFeeds(catalog, current));
      }
    } finally {
      _userRefreshing = false;
      _notify();
    }
  }

  /// 后台分批强制刷新当前之外的分类，避免分类过多时瞬间打爆上游；
  /// 切源或页面销毁后立即停手，不再为旧站发请求。
  Future<void> _refreshOtherFeeds(
    SourceCatalog catalog,
    DramaFeed? current,
  ) async {
    const batch = 5;
    final others = _feeds.values
        .where((feed) => !identical(feed, current))
        .toList();
    for (var i = 0; i < others.length; i += batch) {
      if (_disposed || catalog != _catalog) return;
      await Future.wait([
        for (final feed in others.skip(i).take(batch)) feed.reload(force: true),
      ]);
    }
  }

  void _open() {
    final id = store.source;
    if (id == _catalog?.source.id) return;
    unawaited(repository.cancelCatalog());
    unawaited(repository.cancelRecommendations());
    _dropFeeds();
    if (id.isEmpty) {
      _catalog = null;
      return;
    }
    final catalog = _catalog = SourceCatalog(repository, SourceSite.byId(id));
    // 切源首屏先走缓存秒开：DramaFeed.reload 只在 force=false 时才显示
    // cached()。上一版这里传了 force:true，把缓存显示整段跳过，切源瞬间
    // 只剩一个网络请求在途，列表为空 → 界面显示「这里还没有剧」，必须
    // 手动点刷新才出内容。非 force 的 reload 同样会发起网络刷新，缓存
    // 只是先顶上，拿到新数据后自动替换，不影响「切源要更新」的诉求。
    _select(catalog.recommends ? recommendTab : CatalogCategory.all);
    unawaited(_loadCategories(catalog));
  }

  Future<void> _loadCategories(
    SourceCatalog catalog, {
    bool force = false,
  }) async {
    try {
      await catalog.loadCategories(force: force);
    } catch (_) {}
    if (_disposed || catalog != _catalog) return;
    _notify();
  }

  void _select(CatalogCategory tab, {bool force = false}) {
    final catalog = _catalog!;
    if (recommending) unawaited(repository.cancelRecommendations());
    _tab = tab;
    if (_feeds[tab.id] case final kept?) {
      _feed = kept;
      _ranks = _rankings[tab.id] ?? const {};
      if ((force || kept.items.isEmpty) && !kept.loading) {
        unawaited(kept.reload(force: force));
      }
      _notify();
      return;
    }
    final ranks = _ranks = _rankings[tab.id] = <String, int>{};
    final feed = _feed = _feeds[tab.id] = _createFeed(catalog, tab, ranks);
    unawaited(feed.reload(force: force));
    _notify();
  }

  Future<CatalogPage> _ranking(
    SourceCatalog catalog,
    RankingBoard board,
    Map<String, int> ranks,
    int page,
    bool force,
  ) async {
    final result = await catalog.ranking(board, page: page, force: force);
    for (final item in result.items) {
      ranks[item.drama.id] = item.rank;
    }
    return CatalogPage(
      [for (final item in result.items) item.drama],
      hasMore: result.hasMore,
      warning: result.warning,
      page: result.page,
    );
  }

  Future<CatalogPage> _saved(Future<CatalogPage> request) async {
    final page = await request;
    unawaited(store.refreshDramas(page.items).catchError((Object _) {}));
    return page;
  }

  void _storeChanged() {
    _open();
    _notify();
  }

  void _metadataChanged() {
    final drama = repository.catalogUpdates.latest;
    if (drama == null || drama.source != source?.id) return;
    _catalog?.remember([drama]);
    for (final feed in _feeds.values) {
      feed.update(drama);
    }
    unawaited(store.refreshDrama(drama).catchError((Object _) {}));
  }

  void _dropFeeds() {
    for (final feed in _feeds.values) {
      feed.dispose();
    }
    _feeds.clear();
    _rankings.clear();
    _feed = null;
    _ranks = const {};
    _filter = CatalogFilter.none;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    store.removeListener(_storeChanged);
    repository.catalogUpdates.removeListener(_metadataChanged);
    _dropFeeds();
    unawaited(repository.cancelCatalog());
    unawaited(repository.cancelRecommendations());
    super.dispose();
  }
}
