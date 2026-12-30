import 'core_bridge.dart';
import 'models.dart';
import 'ranking_models.dart';
import 'verify_repair.dart';

String categoryName(String name) {
  final compact = name.trim().replaceAll(RegExp(r'\s+'), '');
  return switch (compact) {
    'AI成人短剧' || 'AI短剧' => 'AI 短剧',
    'AI成人漫剧' || 'AI漫剧' => 'AI 漫剧',
    'AI换脸' => 'AI 换脸',
    'AI魔改' => 'AI 魔改',
    'AI剧' => 'AI 剧',
    '' => '未分类',
    _ => name.trim(),
  };
}

/// 判断错误是否属于「需要人机验证 / 被 Cloudflare 拦」，这类不该盲目重试。
bool _needsVerification(Object error) {
  final text = error.toString();
  return text.contains('验证') ||
      text.contains('challenge') ||
      text.contains('Challenge') ||
      text.contains('Cloudflare') ||
      text.contains('cloudflare');
}

class SourceCatalog {
  SourceCatalog(this.repository, this.source);
  final AppRepository repository;
  final SourceSite source;
  List<CatalogCategory> _remote = const [];
  List<RankingBoard> _boards = const [];
  final _library = <String, Drama>{};

  static const recommendGenre = 'find_drama';
  static const topicPrefix = 'tag:';

  bool get recommends => source.recommends;

  List<RankingBoard> get boards => _boards;

  List<CatalogCategory> get categories {
    final names = <String>{};
    final remote = [
      for (final category in _remote)
        if (category.id.isNotEmpty && names.add(categoryName(category.name)))
          CatalogCategory(category.id, categoryName(category.name)),
    ];
    final topics = remote.any(
      (category) => category.id.startsWith(topicPrefix),
    );
    final local = topics
        ? const <String>[]
        : ({
            for (final drama in _library.values) categoryName(drama.category),
          }.where(names.add).toList()..sort());
    return [
      CatalogCategory.all,
      ...remote,
      for (final name in local)
        CatalogCategory('local:$name', name, local: true),
    ];
  }

  Future<void> loadCategories({bool force = false}) async {
    try {
      remember((await repository.cached(source.id)).items);
    } catch (_) {}
    try {
      _boards = [
        for (final board in await repository.rankingBoards())
          if (board.source == source.id) board,
      ];
    } catch (_) {}
    _remote = await repository.categories(source.id, force: force);
  }

  Future<RankingPage> ranking(
    RankingBoard board, {
    int page = 1,
    bool force = false,
  }) => repository.rankings(board, page: page, force: force);

  void remember(Iterable<Drama> items) {
    for (final drama in items) {
      if (drama.source != source.id) continue;
      _library[drama.id] = _library[drama.id]?.merge(drama) ?? drama;
    }
  }

  Future<CatalogPage> cached(CatalogCategory category) async => _within(
    category,
    await repository.cached(source.id, category: _request(category)),
  );

  Future<CatalogPage> fetch(
    CatalogCategory category, {
    int page = 1,
    bool force = false,
  }) async {
    Future<CatalogPage> once({required bool force}) async {
      // 取页前先用已验证的 WebView 抓进页缓存：p91 等站的列表页走 Go 客户端
      // 会被 Cloudflare 拦（翻页要验证），预抓后模块 host.fetch 直接命中缓存。
      // 模块不支持预抓或站点无通行 cookie 时自动跳过，行为不变。
      await prefetchCatalogPage(
        repository, source.id,
        page: page, category: _request(category),
      );
      final result = await repository.catalog(
        source.id,
        category: _request(category),
        page: page,
        force: force,
      );
      return _within(category, result);
    }

    // 首屏直接等待，不再用 8 秒硬超时后返回空列表——那会把「超时」伪装成
    // 「没有内容」，误报「这里还没有剧」。对齐上游：网络慢就多等一会儿
    // （底层 _call 已有 70 秒上限，不会无限挂起），真失败由上层走错误态+重试。
    return once(force: force);
  }

  Future<CatalogPage> recommendations({
    bool more = false,
    bool force = false,
  }) => repository.recommendations(
    source.id,
    recommendGenre,
    more: more,
    force: force,
  );

  Future<CatalogPage> search(String query, {int page = 1}) async {
    // 搜索页同样先用已验证 WebView 预抓，根治「搜啥词都是空白」。
    await prefetchCatalogPage(
      repository, source.id,
      page: page, query: query,
    );
    var result = await repository.catalog(
      source.id,
      query: query,
      page: page,
    );
    // 站点偶发 200 空正文时，模块会把空页当「没有找到」。若被拦 URL 已登记
    // 进待抓队列，先用已验证 WebView 静默补抓再重试一次，避免把网络抖动
    // 误报成「换个关键词试试」（pending 为空时几乎零开销）。
    if (result.items.isEmpty) {
      final host = Uri.tryParse(source.baseUrl)?.host ?? '';
      if (host.isNotEmpty && await silentRepair(repository, host)) {
        result = await repository.catalog(
          source.id,
          query: query,
          page: page,
        );
      }
    }
    return CatalogPage(
      result.items,
      hasMore: source.pagedSearch && result.hasMore,
      warning: result.warning,
      page: result.page,
      fresh: result.fresh,
    );
  }

  String _request(CatalogCategory category) =>
      category.local ? '' : category.id;

  CatalogPage _within(CatalogCategory category, CatalogPage page) {
    remember(page.items);
    if (!category.local) return page;
    return CatalogPage(
      [
        for (final drama in _library.values)
          if (categoryName(drama.category) == category.name) drama,
      ],
      hasMore: page.hasMore,
      warning: page.warning,
      page: page.page,
      fresh: page.fresh,
    );
  }
}
