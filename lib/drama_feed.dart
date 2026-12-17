import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart';

typedef PageLoader = Future<CatalogPage> Function(int page, bool force);

class DramaFeed extends ChangeNotifier {
  DramaFeed({required this.load, this.cached, this.cumulative = false});
  final PageLoader load;
  final Future<CatalogPage> Function()? cached;
  final bool cumulative;

  List<Drama> _items = const [];
  bool _loading = false;
  bool _loadingMore = false;
  // 用户主动刷新（下拉/刷新按钮）单独标记：这类刷新即便已有内容也要显示
  // 进度条，否则「下拉一下圆圈闪过、界面毫无反应」。与首屏/切源加载区分。
  bool _refreshing = false;
  // 用户主动刷新的进度条最短可见时间。有的源命中缓存/本地抓取几十毫秒就返回，
  // _refreshing 只成立几十毫秒，AnimatedOpacity 连淡入都没走完就收回，
  // 表现就是「这个源刷新完全没有进度条」（换网络站 1~2 秒就能看见）。
  // 只对 force=true 生效：首屏/切源仍按「有内容就不亮」，不会回到「一直在转」。
  // 900 与 ExploreFeed.refresh 的保底一致，分类栏和内容区两条进度条同步走完。
  static const _minProgress = Duration(milliseconds: 900);
  bool _progressHold = false;
  Timer? _progressTimer;
  bool _hasMore = false;
  String _error = '';
  int _next = 1;
  int _generation = 0;
  // 切源/多 tab 并发时 Go beginRead 会 cancel 掉同 session 里 sequence 较小的
  // 那条。这种内部取消只允许静默自愈重试一次，避免一批 tab 同时被 cancel 时
  // 无限互相重试。每次 reload 开一轮时重置。
  bool _cancelRetried = false;
  bool _disposed = false;

  List<Drama> get items => _items;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  /// 是否处于用户主动刷新中（下拉/刷新按钮触发）。
  bool get refreshing => _refreshing;
  /// 进度条是否该显示：
  /// - 首屏/切源：还没内容时才亮，内容一出立即收（避免进度条空跑）；
  /// - 用户主动刷新：即便已有内容也亮，让「下拉一下」有明确反馈；
  ///   并保底 700ms，源再快也能看见。
  bool get showProgress =>
      _progressHold || _refreshing || (_loading && _items.isEmpty);
  bool get hasMore => _hasMore;
  String get error => _error;
  bool get canLoadMore =>
      _hasMore && !_loading && !_loadingMore && _error.isEmpty;

  Future<void> reload({bool force = false}) async {
    final generation = ++_generation;
    _cancelRetried = false;
    _loading = true;
    _loadingMore = false;
    // force=true 来自用户下拉/刷新按钮；首屏切源的 reload 是 force=false。
    _refreshing = force;
    if (force) _holdProgress();
    _error = '';
    _notify();
    if (!force && cached != null) {
      try {
        final page = await cached!();
        if (generation != _generation) return;
        if (page.items.isNotEmpty) {
          _accept(page, more: false, requested: page.page);
          // 有内容能显示就立刻收掉加载条，不再等后台网络请求彻底收尾
          // （否则会出现「内容已经出来了，进度条还在跑七八秒」）。
          _loading = false;
          _notify();
          if (page.fresh && page.warning.isEmpty) return;
        }
      } catch (_) {}
    }
    await _fetch(generation, page: 1, force: force, more: false);
  }

  Future<void> loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final generation = ++_generation;
    _loadingMore = true;
    _error = '';
    _notify();
    await _fetch(generation, page: _next, force: false, more: true);
  }

  void update(Drama drama) {
    if (!_items.any((item) => item.id == drama.id)) return;
    _items = [
      for (final item in _items) item.id == drama.id ? item.merge(drama) : item,
    ];
    _notify();
  }

  Future<void> _fetch(
    int generation, {
    required int page,
    required bool force,
    required bool more,
  }) async {
    try {
      final result = await load(page, force);
      if (generation != _generation) return;
      _accept(result, more: more, requested: page);
    } catch (error) {
      if (generation != _generation) return;
      final text = error.toString();
      final canceled = text.contains('canceled') || text.contains('Canceled');
      if (canceled && !more) {
        // 内部协调取消（切源 / PageView 并发抢占），不是站点失败。
        // 旧逻辑把 canceled 直接吞掉：error 留空 + loading 收尾 + items 空
        // = 误报「这里还没有剧」。改为错峰自愈重试一次：release 掉本轮，
        // 让抢占的请求先落地，再拉一次。重试仍失败则给友好错误态，绝不留空态。
        if (!_cancelRetried) {
          _cancelRetried = true;
          unawaited(_retryAfterCancel(generation, force: force));
          return;
        }
        _error = '网络请求被打断，请重试';
      } else {
        _error = text;
      }
    }
    _loading = _loadingMore = false;
    _refreshing = false;
    _notify();
  }

  /// 被内部取消后错峰自愈：延迟一个短 tick，让抢占请求与切源清理收尾，
  /// 再重拉一次当前页。generation 变了说明已切源，放弃这次重试。
  Future<void> _retryAfterCancel(
    int generation, {
    required bool force,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (_disposed || generation != _generation) return;
    await _fetch(generation, page: 1, force: force, more: false);
  }

  void _accept(CatalogPage page, {required bool more, required int requested}) {
    if (cumulative || !more) {
      _items = page.items;
    } else {
      final known = {for (final item in _items) item.id};
      _items = [
        ..._items,
        for (final item in page.items)
          if (known.add(item.id)) item,
      ];
    }
    final failed = page.warning.isNotEmpty;
    _next = failed ? requested : page.page + 1;
    _hasMore = page.hasMore || failed;
    _error = page.warning;
  }

  /// 用户主动刷新时把进度条保底亮满 [_minProgress]（见字段注释）。
  /// 请求本身更慢时由 _refreshing 继续支撑，这里到期不影响。
  void _holdProgress() {
    _progressHold = true;
    _progressTimer?.cancel();
    _progressTimer = Timer(_minProgress, () {
      _progressHold = false;
      _notify();
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _progressTimer?.cancel();
    _generation++;
    super.dispose();
  }
}
