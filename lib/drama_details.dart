import 'dart:async';

import 'package:flutter/foundation.dart';

import 'core_bridge.dart';
import 'follow_state.dart';
import 'local_store.dart';
import 'models.dart';
import 'verify_repair.dart';

const episodeGroupSize = 30;

class DramaDetails extends ChangeNotifier {
  DramaDetails(this.repository, this.store, Drama drama)
    : _drama = repository.catalogUpdates.current(drama),
      _epoch = store.profileEpoch {
    store.addListener(_notify);
    load();
  }
  final AppRepository repository;
  final LocalStore store;
  final int _epoch;
  Drama _drama;
  List<Episode> _episodes = const [];
  List<DramaSeason> _seasons = const [];
  String _warning = '';
  String? _error;
  bool _loading = false;
  int _group = 0;
  int _generation = 0;
  bool _disposed = false;

  Drama get drama => _drama;
  List<Episode> get episodes => _episodes;
  List<DramaSeason> get seasons => _seasons;
  String get warning => _warning;
  String? get error => _error;
  bool get loading => _loading;
  bool get allowed =>
      store.profileEpoch == _epoch && store.allowsSource(_drama.source);
  WatchEntry? get watch => allowed ? store.watched(_drama.id) : null;
  int get resumeIndex => resumeEpisodeIndex(_episodes, watch);
  int? get currentIndex {
    final number = watch?.episode;
    final index = _episodes.indexWhere((episode) => episode.number == number);
    return index < 0 ? null : index;
  }

  int get groupCount => (_episodes.length / episodeGroupSize).ceil();
  int get group => _group;
  List<Episode> get groupEpisodes => episodesIn(_group);

  /// 指定分组的剧集：详情页选集真 PageView 按 index 构建每一页时用。
  List<Episode> episodesIn(int group) =>
      _episodes.skip(group * episodeGroupSize).take(episodeGroupSize).toList();

  String groupLabel(int group) {
    final start = group * episodeGroupSize;
    final end = (start + episodeGroupSize).clamp(0, _episodes.length) - 1;
    return '${_episodes[start].number}-${_episodes[end].number}';
  }

  void selectGroup(int group) {
    if (group == _group || group < 0 || group >= groupCount) return;
    _group = group;
    _notify();
  }

  Future<void> load() async {
    if (!allowed) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _notify();
    if (!_seasons.any((season) => season.drama.id == _drama.id)) {
      unawaited(_loadSeasons(generation));
    }
    try {
      // 首次失败自动再试一次：站源接口抖动（token 过期、首次握手超时）
      // 非常常见，以前直接显示「剧集信息暂时不可用 / 重试」，要用户手点。
      DramaDetail detail;
      try {
        detail = await repository.detail(_drama);
      } catch (first) {
        final text = first.toString();
        final verifyRelated =
            text.contains('验证') ||
            text.contains('challenge') ||
            text.contains('Challenge') ||
            text.contains('Cloudflare');
        if (verifyRelated) {
          // 验证类错误先「静默补抓」：用上次验证过的那台 WebView 把被拦页面
          // 重新抓回来写进页缓存，再重试一次。cookie 还在就会直接成功，不用
          // 再弹「去验证」——这是 iDuanJu「验证一次管很多天」的做法在同步
          // FFI 架构下的等价实现。只有补抓也拿不到内容时才交给人工验证。
          final baseUrl = verifyBaseUrl(
            SourceSite.byId(_drama.source),
            text,
          );
          final host = Uri.tryParse(baseUrl)?.host ?? '';
          final repaired =
              host.isNotEmpty && await silentRepair(repository, host);
          if (!repaired) rethrow;
          detail = await repository.detail(_drama);
        } else {
          // 非验证类失败（接口抖动、首次握手超时）直接再试一次。
          detail = await repository.detail(_drama);
        }
      }
      if (!_current(generation)) return;
      _drama = repository.catalogUpdates.current(_drama).merge(detail.drama);
      _episodes = detail.episodes;
      _warning = detail.warning;
      _group = groupCount == 0 ? 0 : resumeIndex ~/ episodeGroupSize;
      _loading = false;
      _notify();
      repository.catalogUpdates.publish(_drama, retryCover: true);
      unawaited(store.refreshDrama(_drama).catchError((Object _) {}));
      unawaited(_supplement(generation));
    } catch (error) {
      if (!_current(generation)) return;
      _error = error.toString();
      _loading = false;
      _notify();
      repository.catalogUpdates.publish(_drama, retryCover: true);
    }
  }

  Future<void> _loadSeasons(int generation) async {
    try {
      final seasons = await repository.seasons(_drama);
      if (!_current(generation)) return;
      _seasons = seasons;
      _notify();
    } catch (_) {}
  }

  Future<void> selectSeason(DramaSeason season) async {
    if (!allowed || season.drama.id == _drama.id) return;
    _drama = repository.catalogUpdates.current(season.drama);
    _episodes = const [];
    _warning = '';
    _group = 0;
    _notify();
    await load();
  }

  Future<void> _supplement(int generation) async {
    try {
      final fresh = await repository.supplementMetadata(_drama);
      if (fresh == null || !_current(generation)) return;
      _drama = _drama.merge(fresh);
      _notify();
      repository.catalogUpdates.publish(_drama);
      await store.refreshDrama(_drama);
    } catch (_) {}
  }

  bool _current(int generation) =>
      !_disposed && generation == _generation && allowed;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    store.removeListener(_notify);
    super.dispose();
  }
}
