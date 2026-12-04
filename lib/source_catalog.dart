import 'core_bridge.dart';
import 'models.dart';
import 'ranking_models.dart';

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
    // 首屏失败/返回空时静默重试：站源接口经常抖一下（token 过期、首次握手
    // 超时、CF 挑战刚过 cookie 未生效）。以前只重试一次且不间隔，仍会弹
    // 「这里还没有剧」逼用户手动点刷新——尤其是全新安装、目录缓存为空的
    // 站源。这里带退避多试几次，绝大多数首屏抖动在用户看到空态前就恢复。
    Future<CatalogPage> once({required bool force}) async {
      final result = await repository.catalog(
        source.id,
        category: _request(category),
        page: page,
        force: force,
      );
      return _within(category, result);
    }

    // 翻页不重试：翻页失败重试会重复追加、拖慢体验；只救首屏。
    if (page > 1) return once(force: force);

    const attemptDelays = [
      Duration(milliseconds: 450),
      Duration(milliseconds: 900),
      Duration(milliseconds: 1500),
    ];
    CatalogPage? last;
    Object? lastError;
    // 第 1 次沿用调用方的 force；后续几次强制绕过缓存重抓。
    for (var attempt = 0; attempt <= attemptDelays.length; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(attemptDelays[attempt - 1]);
      }
      try {
        final result = await once(force: force || attempt > 0);
        if (result.items.isNotEmpty) return result;
        last = result;
      } catch (error) {
        // 人机验证错误不要重试：再试只会把同样的挑战再跑一遍，
        // 原样抛给界面走「去验证」入口（见 lib/verify_repair.dart）。
        if (_needsVerification(error)) rethrow;
        lastError = error;
        last = null;
      }
    }
    // 全部尝试都异常：抛最后一个错误，让界面走错误态而不是空态。
    if (lastError != null) throw lastError;
    return last ?? CatalogPage(const []);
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
    final result = await repository.catalog(
      source.id,
      query: query,
      page: page,
    );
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
