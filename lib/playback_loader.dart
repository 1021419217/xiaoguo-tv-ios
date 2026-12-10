import 'core_bridge.dart';
import 'models.dart';
import 'verify_repair.dart';

class PlaybackLoader {
  PlaybackLoader(this.repository);

  final AppRepository repository;
  int _generation = 0;
  bool _closed = false;

  Future<PlaybackPlan?> load(
    Drama drama,
    Episode episode, {
    int quality = 0,
    bool localOnly = false,
    bool online = false,
  }) {
    final site = SourceSite.byId(drama.source);
    return _load(() async {
      if (online) {
        return repository.resolveOnline(drama, episode, quality: quality);
      }
      if (localOnly) {
        final plan = await repository.localPlayback(drama, episode);
        if (plan == null || !plan.local) {
          throw AppFailure('本地视频不可用，请重新下载或选择在线播放。', code: 'local_media');
        }
        return plan;
      }
      // 取页前预抓（当前只 p91 支持）：用已验证 WebView 把详情页抓进页缓存，
      // resolve 里的 host.fetch 直接命中，不再赌失败后补抓的时序。
      await _prefetchIfSupported(drama, site);
      return repository.resolve(drama, episode, quality: quality);
    }, site: site);
  }

  Future<PlaybackPlan?> fallback(PlaybackPlan current) =>
      _load(() => repository.fallback(current));

  Future<PlaybackPlan?> use(PlaybackPlan prepared) =>
      _load(() async => prepared);

  Future<PlaybackPlan?> _load(
    Future<PlaybackPlan> Function() resolve, {
    SourceSite? site,
  }) async {
    if (_closed) {
      return null;
    }
    final generation = ++_generation;
    try {
      await repository.cancelPlayback();
      if (_closed || generation != _generation) {
        return null;
      }
      final plan = await resolve();
      if (_closed || generation != _generation) {
        await repository.release(plan.session);
        return null;
      }
      return plan;
    } catch (error) {
      if (_closed || generation != _generation) {
        return null;
      }
      // 验证类失败先「静默补抓」一次：用上次验证过的那台 WebView 把被拦页面
      // 抓回页缓存再重试，cookie 还在就直接成功，不用弹「去验证」。
      // 只有补抓也拿不到内容时才把错误抛给界面（那里才显示验证入口）。
      final text = error.toString();
      final host = Uri.tryParse(verifyBaseUrl(site, text))?.host ?? '';
      if (host.isNotEmpty && needsBrowserVerify(text)) {
        final repaired = await silentRepair(repository, host);
        if (repaired) {
          final plan = await resolve();
          if (_closed || generation != _generation) {
            await repository.release(plan.session);
            return null;
          }
          return plan;
        }
      }
      rethrow;
    }
  }

  Future<void> _prefetchIfSupported(Drama drama, SourceSite? site) async {
    try {
      final host = Uri.tryParse(site?.baseUrl ?? '')?.host ?? '';
      if (host.isEmpty) return;
      final url = await repository.prefetchUrl(drama);
      if (url.isEmpty) return;
      await prefetchPage(repository, url, host);
    } catch (_) {
      // 预抓是加速手段，异常不能挡住正常播放流程。
    }
  }

  Future<void> close() async {
    _closed = true;
    _generation++;
    await repository.cancelPlayback();
  }
}
