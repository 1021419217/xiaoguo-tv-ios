import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'danmaku_models.dart';
import 'background_downloads.dart';
import 'local_store.dart';
import 'ranking_models.dart';
import 'cover_decoder.dart';
import 'catalog_updates.dart';
import 'download_collections.dart';
import 'resource_settings.dart';
import 'diary_service.dart';
import 'app_update.dart';
import 'source_account.dart';
import 'slider_captcha_solver.dart';
import 'source_modules.dart';

typedef _NativeRequest = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _DartRequest = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _NativeFree = Void Function(Pointer<Utf8>);
typedef _DartFree = void Function(Pointer<Utf8>);

String _nativeRequest(String body) {
  final DynamicLibrary library;
  if (Platform.isAndroid) {
    library = DynamicLibrary.open('libduanju_core.so');
  } else if (Platform.isWindows) {
    library = DynamicLibrary.open(
      path.join(path.dirname(Platform.resolvedExecutable), 'duanju_core.dll'),
    );
  } else if (Platform.isIOS || Platform.isMacOS) {
    library = DynamicLibrary.process();
  } else {
    throw UnsupportedError('当前支持 Android、iOS、Windows 和 macOS');
  }
  final request = library.lookupFunction<_NativeRequest, _DartRequest>(
    'DuanjuRequest',
  );
  final free = library.lookupFunction<_NativeFree, _DartFree>('DuanjuFree');
  final input = body.toNativeUtf8();
  Pointer<Utf8> output = nullptr;
  try {
    output = request(input);
    if (output == nullptr) {
      throw StateError('本地核心没有返回结果');
    }
    return output.toDartString();
  } finally {
    malloc.free(input);
    if (output != nullptr) {
      free(output);
    }
  }
}

class AppFailure implements Exception {
  AppFailure(this.message, {this.code = ''});
  final String message;
  final String code;
  @override
  String toString() => message;
}

abstract class AppRepository {
  Future<ResourceSettings> resourceSettings() async => const ResourceSettings();
  Future<ResourceSettings> saveResourceSettings(
    ResourceSettings settings,
  ) async => throw AppFailure('当前环境不支持资源设置');
  final catalogUpdates = CatalogUpdates();
  Future<void> cancelPreload() async {}
  Future<PlaybackPlan?> preload(
    Drama drama,
    Episode episode, {
    int quality = 0,
    bool online = false,
  }) async => null;
  Future<List<CastDevice>> castDevices() async => throw AppFailure('当前环境不支持投屏');
  Future<void> castPlay(
    CastDevice device,
    Drama drama,
    Episode episode, {
    int quality = 0,
    double position = 0,
  }) async => throw AppFailure('当前环境不支持投屏');
  Future<CastStatus> castStatus() async => throw AppFailure('当前环境不支持投屏');
  Future<void> castControl(String command, {double position = 0}) async {}
  Future<bool> castActive() async => false;
  Future<void> cancelDanmaku() async {}
  Future<DanmakuPage> danmaku(
    PlaybackPlan plan, {
    required int startMs,
    required int durationMs,
  }) async => throw AppFailure('当前环境不支持弹幕');
  /// 读取站点的登录态（不返回 cookie 值本身）与模块保存的用户名。
  Future<SourceLoginStatus> challengeStatus(
    String source,
    String host,
  ) async => const SourceLoginStatus();
  /// 清除站点的验证凭据与模块缓存的用户名（账号卡片「退出」）。
  Future<bool> clearChallenge(String source, String host) async => false;
  /// 保存 WebView 解站点验证拿到的 cookie 与真实 UA。
  Future<bool> saveChallenge(
    String host,
    String cookie, {
    String userAgent = '',
  }) async => false;
  /// 注入 WebView 抓回的页面，模块取页时命中即用。
  Future<bool> setWebPage(String url, String body) async => false;
  /// 取出被 Cloudflare 挑战、待 WebView 重抓的 URL。
  Future<List<String>> pendingWebPages() async => const [];
  /// 只读查看待抓 URL，不清空：播放页自动重抓用。
  Future<List<String>> peekPendingWebPages() async => const [];
  /// 该主机是否已有通行 cookie。
  Future<bool> challengeReady(String host) async => false;
  /// 该主机最近一次被 403/429 拦下的真实 URL，验证后补抓用。
  Future<String> blockedUrl(String host) async => '';
  Future<void> cancelCatalog() async {}
  Future<void> cancelSuggestions() async {}
  Future<void> cancelRecommendations() async {}
  Future<Drama?> supplementMetadata(Drama drama) async => null;
  Future<List<DramaSeason>> seasons(Drama drama) async => const [];
  Future<Drama> followCheck(Drama drama) async => (await detail(drama)).drama;
  Future<CatalogPage> recommendations(
    String source,
    String genre, {
    bool more = false,
    bool force = false,
  }) async => throw AppFailure('当前环境不支持推荐');
  Future<List<RankingBoard>> rankingBoards() async => const [];
  Future<RankingPage> rankings(
    RankingBoard board, {
    int page = 1,
    bool force = false,
  }) async => throw AppFailure('当前环境不支持榜单');
  Future<List<CatalogCategory>> categories(
    String source, {
    bool force = false,
  }) async => const [CatalogCategory.all];
  bool get supportsSourceManagement => false;
  Future<List<SourceModule>> modules() async => const [];
  Future<ModuleStore> moduleIndex() async => throw AppFailure('当前环境不支持模块商店');
  Future<ModuleStore> personalModuleIndex() async => throw AppFailure('当前环境不支持个人仓库');
  Future<SourceModule> prepareModule({
    String file = '',
    String url = '',
    String indexed = '',
    bool bundled = false,
  }) async => throw AppFailure('当前环境不支持安装模块');
  Future<SourceModule> preparePersonalModule({String indexed = ''}) async =>
      throw AppFailure('当前环境不支持安装个人仓库模块');
  Future<String> installModule(String token) async =>
      throw AppFailure('当前环境不支持安装模块');
  Future<void> uninstallModule(String id) async =>
      throw AppFailure('当前环境不支持卸载模块');
  Future<({String path, String name})> exportModules(List<String> ids) async =>
      throw AppFailure('当前环境不支持导出模块');
  Map<String, int> missingSourceDownloads() => const {};
  Future<List<String>> suggestions(String source, String query) async =>
      const [];
  Future<Map<String, dynamic>> storage() async => {};
  Future<String> downloadDirectory() async =>
      (await storage())['directory'] as String? ?? '';
  Future<({String path, String reason})> moveDownloads(
    String directory,
  ) async => throw AppFailure('当前环境不支持迁移');
  Future<int> workLease(String id, String command) async => 0;
  Future<int> cacheBytes() async => 0;
  Future<void> clearCache() async => throw AppFailure('当前环境不支持清理缓存');
  Future<List<String>> deleteAllData() async => throw AppFailure('当前环境不支持删除数据');
  bool get supportsDownloads => false;
  Future<List<DownloadJob>> downloads() async => [];
  Future<int> enqueueDownloads(
    DramaDetail detail,
    List<Episode> episodes, {
    int quality = 0,
  }) async => throw AppFailure('当前环境不支持下载');
  Future<void> controlDownloads(String command, {String id = ''}) async {}
  Future<void> eraseSourceDownloads(String source) async {}
  Future<DownloadConversion> beginConversion(String id) async =>
      throw AppFailure('当前环境不支持处理下载');
  Future<void> finishConversion(String id, String result) async {}
  Future<DownloadBatchResult> controlDownloadBatch(
    String command,
    List<String> ids,
  ) async {
    final completed = <String>[], failures = <String, String>{};
    for (final id in ids.toSet()) {
      try {
        await controlDownloads(command, id: id);
        completed.add(id);
      } catch (error) {
        failures[id] = error.toString();
      }
    }
    return DownloadBatchResult(completed: completed, failures: failures);
  }

  Future<int> updateDownloadCollection(
    DramaDetail detail,
    List<Episode> episodes, {
    int quality = 0,
  }) => enqueueDownloads(detail, episodes, quality: quality);
  Future<PlaybackPlan?> localPlayback(Drama drama, Episode episode) async =>
      null;
  Future<PlaybackPlan> resolveOnline(
    Drama drama,
    Episode episode, {
    int quality = 0,
  }) => resolve(drama, episode, quality: quality);
  Future<AppUpdate?> checkUpdate(String version) async => null;
  Future<void> reportUsage(String version) async {}
  Future<bool> sourceDevices(String source, {bool register = false}) async =>
      true;
  Future<SourceAccount> sourceAccount(String source) async =>
      const SourceAccount();
  Future<SliderCaptcha> sourceAccountCaptcha(String source) async =>
      throw AppFailure('当前版本不支持登录此站源');
  Future<SourceAccount> sourceAccountLogin(
    String source,
    Map<String, Object?> payload,
  ) async => throw AppFailure('当前版本不支持登录此站源');
  Future<SourceAccount> sourceAccountLogout(String source) async =>
      const SourceAccount();
  Future<String> installId() async => '';
  Future<SourceAccount> ensureGuestSourceAccount(String source) async =>
      sourceAccount(source);
  Future<void> initialize();
  Future<CatalogPage> catalog(
    String source, {
    int page = 1,
    String query = '',
    String category = '',
    bool force = false,
  });
  Future<CatalogPage> cached(String source, {String category = ''});

  /// 取某位作者在该站源里的其它作品。站源不支持时抛 AppFailure。
  Future<CatalogPage> authorCatalog(
    String source, {
    String author = '',
    String authorId = '',
    String authorUrl = '',
    int page = 1,
  }) async => throw AppFailure('该站源暂不支持作者主页');
  Future<String> cover(Drama drama, {bool force = false});
  bool coverCached(Drama drama) => false;

  /// 已缓存封面的本地路径，同步返回；没有缓存时返回 null。
  String? cachedCoverPath(Drama drama) => null;
  Future<DramaDetail> detail(Drama drama);

  /// 询问模块：取这个视频详情/播放信息时将要请求的 URL。
  /// 空串表示模块不支持预抓（默认行为不变）。
  Future<String> prefetchUrl(Drama drama) async => '';

  /// 询问模块：取这一页列表/搜索时将要请求的 URL（p91 等站源）。
  /// 空串表示模块不支持预抓（默认行为不变）。
  Future<String> prefetchListUrl(
    String source, {
    int page = 1,
    String query = '',
    String category = '',
  }) async => '';

  /// 探测某一集的可用清晰度（只解析播放地址，不建会话、不预取）。
  Future<QualityProbe> qualities(Drama drama, Episode episode) async =>
      const QualityProbe();
  Future<PlaybackPlan> resolve(Drama drama, Episode episode, {int quality = 0});
  Future<PlaybackPlan> fallback(PlaybackPlan current);
  Future<void> cancelPlayback();
  Future<void> release(String session);
}

class NativeRepository extends AppRepository {
  static final _coverDecoder = CoverDecoder();
  static final _coverPaths = <String, String>{};
  static final _coverById = <String, String>{};
  NativeRepository({this.background = false});
  final bool background;
  LocalStore? access;
  final _readOwner = DateTime.now().microsecondsSinceEpoch.toString();
  int _readSequence = 0;
  final _activeReads = <String, int>{};

  /// 把分类 id 转成只含 [0-9a-zA-Z-_:.] 的稳定 key，供 Go native session 使用。
  /// slug 原样保留（可读）；含中文/空格/其他字符时用其码点 hash 代替，
  /// 保证不同分类得到不同 session、且都通过 native 的字符集校验。
  static String _scopeKey(String value) {
    if (value.isEmpty) return 'all';
    if (RegExp(r'^[0-9a-zA-Z._-]+$').hasMatch(value)) return value;
    return 'h${value.hashCode.toUnsigned(32).toRadixString(16)}';
  }

  void _adminPermission() {
    if (access != null && (access!.locked || !access!.profile.admin)) {
      throw AppFailure('仅管理员可修改本机资源设置');
    }
  }

  @override
  Future<ResourceSettings> resourceSettings() async {
    _adminPermission();
    return ResourceSettings.fromJson(
      await _call({'action': 'resourceSettings'}),
    );
  }

  @override
  Future<ResourceSettings> saveResourceSettings(
    ResourceSettings settings,
  ) async {
    _adminPermission();
    return ResourceSettings.fromJson(
      await _call({
        'action': 'saveResourceSettings',
        'settings': settings.toJson(),
      }),
    );
  }

  Future<Map<String, dynamic>> _read(
    String scope,
    Map<String, dynamic> input,
  ) async {
    final sequence = ++_readSequence;
    _activeReads[scope] = sequence;
    try {
      return await _call({
        ...input,
        'session': '$_readOwner:$scope',
        'sequence': sequence,
      });
    } finally {
      if (_activeReads[scope] == sequence) _activeReads.remove(scope);
    }
  }

  Future<void> _cancelReads(String prefix) async {
    final reads = _activeReads.entries
        .where((entry) => entry.key.startsWith(prefix))
        .toList();
    await Future.wait(
      reads.map((entry) async {
        try {
          await _call({
            'action': 'cancelRead',
            'session': '$_readOwner:${entry.key}',
            'sequence': entry.value,
          });
        } catch (_) {}
      }),
    );
  }

  @override
  Future<void> cancelDanmaku() => _cancelReads('danmaku');

  @override
  Future<void> cancelPreload() => _cancelReads('preload');

  @override
  Future<PlaybackPlan?> preload(
    Drama drama,
    Episode episode, {
    int quality = 0,
    bool online = false,
  }) async => PlaybackPlan.fromJson(
    await _read('preload', {
      'action': 'preload',
      'drama': drama.toJson(),
      'chapter': episode.raw,
      'index': episode.number,
      'quality': quality,
      'force': online || access?.canDownload == false,
    }),
  );

  @override
  Future<DanmakuPage> danmaku(
    PlaybackPlan plan, {
    required int startMs,
    required int durationMs,
  }) async {
    if (plan.local || plan.session.isEmpty || plan.danmakuId.isEmpty) {
      throw AppFailure('本集暂不支持弹幕');
    }
    return DanmakuPage.fromJson(
      await _read('danmaku', {
        'action': 'danmaku',
        'playbackSession': plan.session,
        'startMs': startMs,
        'durationMs': durationMs,
      }),
      episodeId: plan.danmakuId,
      startMs: startMs,
      durationMs: durationMs,
    );
  }

  @override
  Future<List<CastDevice>> castDevices() async {
    final result = await _call({'action': 'cast', 'command': 'discover'});
    return [
      for (final row in (result['items'] as List? ?? []).whereType<Map>())
        (id: row['id'] as String? ?? '', name: row['name'] as String? ?? ''),
    ];
  }

  @override
  Future<void> castPlay(
    CastDevice device,
    Drama drama,
    Episode episode, {
    int quality = 0,
    double position = 0,
  }) async {
    try {
      await BackgroundDownloads.ensureStarted();
    } on AppFailure {
      DiaryService.add('[Cast] 后台服务未启动，应用退到后台后投屏可能中断');
    }
    await _call({
      'action': 'cast',
      'command': 'play',
      'device': device.id,
      'drama': drama.toJson(),
      'chapter': episode.raw,
      'index': episode.number,
      'quality': quality,
      'startMs': (position * 1000).round(),
    });
  }

  @override
  Future<CastStatus> castStatus() async {
    final result = await _call({'action': 'cast', 'command': 'status'});
    return (
      state: result['state'] as String? ?? 'stopped',
      position: intValue(result['positionMs']) / 1000,
      duration: intValue(result['durationMs']) / 1000,
    );
  }

  @override
  Future<void> castControl(String command, {double position = 0}) async {
    await _call({
      'action': 'cast',
      'command': command,
      'startMs': (position * 1000).round(),
    });
  }

  @override
  Future<bool> castActive() async =>
      (await _call({'action': 'cast', 'command': 'active'}))['active'] == true;

  @override
  Future<void> cancelCatalog() => _cancelReads('catalog-');
  @override
  Future<void> cancelSuggestions() => _cancelReads('suggestions');
  @override
  Future<void> cancelRecommendations() => _cancelReads('recommendations-');

  @override
  Future<CatalogPage> recommendations(
    String source,
    String genre, {
    bool more = false,
    bool force = false,
  }) async {
    _authorize(source);
    return CatalogPage.fromJson(
      await _read('recommendations-$source-$genre', {
        'action': 'recommendations',
        'source': source,
        'category': genre,
        'command': more ? 'more' : '',
        'force': force,
      }),
    );
  }

  @override
  Future<Drama?> supplementMetadata(Drama drama) async {
    if (!SourceSite.byId(drama.source).metadata) return null;
    final result = await _read('metadata', {
      'action': 'metadata',
      'drama': drama.toJson(),
    });
    return Drama.fromJson(Map<String, dynamic>.from(result['drama'] as Map));
  }

  @override
  Future<Drama> followCheck(Drama drama) async {
    _authorize(drama.source);
    final result = await _call({
      'action': 'followCheck',
      'drama': drama.toJson(),
    });
    return Drama.fromJson(Map<String, dynamic>.from(result['drama'] as Map));
  }

  @override
  bool get supportsSourceManagement => true;

  @override
  Future<List<RankingBoard>> rankingBoards() async {
    final result = await _call({'action': 'rankingBoards'});
    return [
          for (final row in result['items'] as List? ?? [])
            RankingBoard.fromJson(Map<String, dynamic>.from(row as Map)),
        ]
        .where(
          (board) =>
              SourceSite.isAvailable(board.source) &&
              (access?.allowsSource(board.source) ?? true),
        )
        .toList();
  }

  @override
  Future<RankingPage> rankings(
    RankingBoard board, {
    int page = 1,
    bool force = false,
  }) async {
    _authorize(board.source);
    return RankingPage.fromJson(
      await _call({
        'action': 'rankings',
        'board': board.id,
        'page': page,
        'force': force,
      }),
    );
  }

  void _authorize(String source, {bool download = false}) {
    if (!SourceSite.isAvailable(source)) {
      throw AppFailure('当前版本不包含此站源');
    }
    if (access == null) return;
    if (access!.locked ||
        !access!.allowsSource(source) ||
        download && !access!.canDownload) {
      throw AppFailure('当前用户没有此操作权限');
    }
  }

  void _downloadPermission() {
    if (access != null && (access!.locked || !access!.canDownload)) {
      throw AppFailure('当前用户仅支持在线观看');
    }
  }

  @override
  Future<List<String>> suggestions(String source, String query) async {
    _authorize(source);
    final result = await _read('suggestions', {
      'action': 'suggestions',
      'source': source,
      'query': query,
    });
    return (result['items'] as List? ?? []).whereType<String>().toList();
  }

  @override
  Future<String> downloadDirectory() async {
    _downloadPermission();
    return (await _call({'action': 'downloadDirectory'}))['directory']
            as String? ??
        '';
  }

  @override
  Future<Map<String, dynamic>> storage() async {
    _downloadPermission();
    return _call({'action': 'storage'});
  }

  @override
  Future<({String path, String reason})> moveDownloads(String directory) async {
    _downloadPermission();
    if (access != null && !access!.profile.admin) {
      throw AppFailure('仅管理员可更改下载目录');
    }
    await BackgroundDownloads.ensureStarted();
    await workLease('storage', 'start');
    try {
      final result = await _call({
        'action': 'moveDownloads',
        'directory': directory,
      });
      return (
        path: result['leftover'] as String? ?? '',
        reason: result['leftoverReason'] as String? ?? '',
      );
    } finally {
      await workLease('storage', 'end');
    }
  }

  @override
  Future<int> workLease(String id, String command) async => intValue(
    (await _call({
      'action': 'workLease',
      'jobId': id,
      'command': command,
    }))['count'],
  );

  @override
  Future<int> cacheBytes() async =>
      intValue((await _call({'action': 'cache'}))['bytes']);

  @override
  Future<void> clearCache() async {
    await _call({'action': 'clearCache'});
    _coverPaths.clear();
    _coverById.clear();
  }

  @override
  Future<List<String>> deleteAllData() async {
    if (access != null && !access!.profile.admin) {
      throw AppFailure('仅管理员可删除全部数据');
    }
    await workLease('storage', 'start');
    try {
      final result = await _call({'action': 'deleteAllData'});
      return [
        for (final item in result['leftover'] as List? ?? const []) '$item',
      ];
    } catch (_) {
      await workLease('storage', 'end');
      rethrow;
    }
  }

  int _playbackSequence = DateTime.now().microsecondsSinceEpoch;
  (String, List<DownloadJob>) _downloadCache = ('', const []);
  List<DownloadJob> _visibleDownloads = const [];

  @override
  Future<AppUpdate?> checkUpdate(String version) async {
    final result = await _call({'action': 'checkUpdate', 'version': version});
    return result['available'] == true
        ? AppUpdate(
            version: result['version'] as String,
            url: result['url'] as String,
          )
        : null;
  }

  @override
  Future<void> reportUsage(String version) async {
    await _call({'action': 'reportUsage', 'version': version});
  }

  @override
  Future<bool> sourceDevices(String source, {bool register = false}) async =>
      (await _call({
        'action': 'sourceDevices',
        'source': source,
        if (register) 'command': 'register',
      }))['ready'] ==
      true;

  void _sourceAccountPermission() {
    if (access != null && (access!.locked || !access!.profile.admin)) {
      throw AppFailure('仅管理员可登录或退出站源账号');
    }
  }

  @override
  Future<SourceAccount> sourceAccount(String source) async =>
      SourceAccount.fromJson(
        await _call({'action': 'sourceAccount', 'source': source}),
      );

  @override
  Future<SliderCaptcha> sourceAccountCaptcha(String source) async {
    _sourceAccountPermission();
    return SliderCaptcha.fromJson(
      await _call({
        'action': 'sourceAccount',
        'source': source,
        'command': 'captcha',
      }),
    );
  }

  @override
  Future<SourceAccount> sourceAccountLogin(
    String source,
    Map<String, Object?> payload,
  ) async {
    _sourceAccountPermission();
    return SourceAccount.fromJson(
      await _call({
        'action': 'sourceAccount',
        'source': source,
        'command': 'login',
        'account': payload,
      }),
    );
  }

  @override
  Future<SourceAccount> sourceAccountLogout(String source) async {
    _sourceAccountPermission();
    return SourceAccount.fromJson(
      await _call({
        'action': 'sourceAccount',
        'source': source,
        'command': 'logout',
      }),
    );
  }

  @override
  Future<String> installId() async =>
      (await _call({'action': 'installId'}))['id'] as String? ?? '';

  final _guestLogins = <String, Future<SourceAccount>>{};

  @override
  Future<SourceAccount> ensureGuestSourceAccount(String source) async {
    _sourceAccountPermission();
    final pending = _guestLogins[source];
    if (pending != null) return pending;
    late final Future<SourceAccount> future;
    future = _ensureGuestSourceAccount(source).whenComplete(() {
      if (identical(_guestLogins[source], future)) {
        _guestLogins.remove(source);
      }
    });
    _guestLogins[source] = future;
    return future;
  }

  Future<SourceAccount> _ensureGuestSourceAccount(String source) async {
    final current = await sourceAccount(source);
    if (current.loggedIn || !current.guest) return current;
    final id = (await installId()).trim();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      throw AppFailure('设备号无效');
    }
    try {
      final registered = await _guestAccount(source, 'register', id);
      if (registered.loggedIn) return registered;
    } catch (failure) {
      if (!_guestAccountExists(failure)) rethrow;
    }
    return _guestAccount(source, 'login', id);
  }

  Future<SourceAccount> _guestAccount(
    String source,
    String command,
    String id,
  ) async {
    final scene = command == 'register' ? 'register' : 'login';
    for (var attempt = 0; attempt < 3; attempt++) {
      final captcha = await _guestCaptcha(source, scene);
      final track = await solveSliderCaptcha(captcha);
      try {
        return SourceAccount.fromJson(
          await _call({
            'action': 'sourceAccount',
            'source': source,
            'command': command,
            'account': {
              'identifier': id,
              'password': id,
              'captchaId': captcha.id,
              'track': track.toJson(),
            },
          }),
        );
      } catch (failure) {
        if (attempt == 2 || !_guestCaptchaFailure(failure)) rethrow;
      }
    }
    throw AppFailure('安全验证失败');
  }

  Future<SliderCaptcha> _guestCaptcha(String source, String scene) async =>
      SliderCaptcha.fromJson(
        await _call({
          'action': 'sourceAccount',
          'source': source,
          'command': 'captcha',
          'account': {'scene': scene},
        }),
      );

  bool _guestCaptchaFailure(Object failure) {
    final message = '$failure';
    return message.contains('安全验证') || message.contains('验证码');
  }

  bool _guestAccountExists(Object failure) {
    final message = '$failure';
    return message.contains('已存在') ||
        message.contains('已注册') ||
        message.contains('重复') ||
        message.contains('占用');
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> input) async {
    try {
      final action = input['action'] as String;
      final unrestricted =
          {
            'initialize',
            'release',
            'cancelPlayback',
            'cancelRead',
            'updateSystemProxy',
          }.contains(action) ||
          action == 'workLease' && input['command'] == 'end' ||
          action == 'finishConversion' ||
          action == 'cast' && {'stop', 'active'}.contains(input['command']) ||
          action == 'lan' &&
              {
                'stop',
                'respond',
                'cancel',
                'disconnect',
              }.contains(input['command']);
      final epoch = access?.profileEpoch;
      if (!unrestricted && access?.locked == true) throw AppFailure('请先解锁当前用户');
      if ({
        'catalog',
        'cached',
        'categories',
        'recommendations',
        'cachedRecommendations',
        'suggestions',
      }.contains(action)) {
        _authorize(input['source'] as String);
      }
      if ({
            'cover',
            'prepareCover',
            'detail',
            'seasons',
            'metadata',
            'qualities',
            'resolve',
            'preload',
            'enqueueDownloads',
            'localPlayback',
          }.contains(action) ||
          action == 'cast' && input['command'] == 'play') {
        _authorize(
          (input['drama'] as Map)['source'] as String,
          download: action == 'enqueueDownloads' || action == 'localPlayback',
        );
      }
      if (!unrestricted &&
          {
            'downloads',
            'controlDownloads',
            'controlDownloadBatch',
            'beginConversion',
            'storage',
            'downloadDirectory',
            'moveDownloads',
            'workLease',
          }.contains(action)) {
        _downloadPermission();
      }
      if (action == 'resolve' && access != null && !access!.canDownload) {
        input['force'] = true;
      }
      final body = jsonEncode(input);
      final response =
          await Isolate.run(
            () => jsonDecode(_nativeRequest(body)) as Map<String, dynamic>,
          ).timeout(
            Duration(
              seconds: action == 'moveDownloads' || action == 'deleteAllData'
                  ? 620
                  : action == 'danmaku'
                  ? 15
                  : action == 'preload'
                  ? 20
                  : 70,
            ),
          );
      if (response['ok'] != true) {
        throw AppFailure(
          response['error'] as String? ?? '读取失败，请重试',
          code: response['code'] as String? ?? '',
        );
      }
      final data = response['data'];
      if (!unrestricted && epoch != access?.profileEpoch) {
        if (data is Map && data['session'] is String) {
          await release(data['session'] as String);
        }
        if (action == 'workLease' && input['command'] == 'start') {
          await workLease(input['jobId'] as String, 'end');
        }
        throw AppFailure('用户已切换，请重新操作');
      }
      return data is Map ? Map<String, dynamic>.from(data) : {};
    } on AppFailure {
      rethrow;
    } on TimeoutException {
      if (input['session'] is String &&
          input['sequence'] is int &&
          {
            'catalog',
            'categories',
            'suggestions',
            'recommendations',
            'metadata',
            'danmaku',
            'preload',
          }.contains(input['action'])) {
        unawaited(
          _call({
            'action': 'cancelRead',
            'session': input['session'],
            'sequence': input['sequence'],
          }).catchError((Object _) => <String, dynamic>{}),
        );
      }
      DiaryService.add('[Core] ${input['action']} 超时');
      throw AppFailure(
        const {
              'catalog',
              'categories',
              'suggestions',
              'recommendations',
              'rankings',
              'rankingBoards',
              'metadata',
              'danmaku',
              'preload',
              'detail',
              'seasons',
              'followCheck',
              'resolve',
              'fallback',
            }.contains(input['action'])
            ? '站源响应超时，请重试'
            : '操作超时，请重试',
      );
    } catch (error) {
      DiaryService.add('[Core] ${input['action']} 调用异常：$error');
      final text = '$error';
      throw AppFailure(
        error is UnsupportedError ||
                text.contains('Failed to load dynamic library') ||
                text.contains('Failed to lookup symbol')
            ? '本地核心加载失败，请使用完整安装包重新安装'
            : '应用内部出错，请重试；反复出现时请带上日记反馈',
      );
    }
  }

  void _installSources(Object? rows) {
    SourceSite.install([
      for (final row in rows as List? ?? const [])
        SourceSite.fromJson(Map<String, dynamic>.from(row as Map)),
    ]);
    access?.sourcesChanged();
  }

  @override
  Future<SourceLoginStatus> challengeStatus(String source, String host) async {
    if (host.isEmpty) return const SourceLoginStatus();
    final result = await _call({
      'action': 'challengeStatus',
      'source': source,
      'host': host,
    });
    return SourceLoginStatus.fromJson(result);
  }

  @override
  Future<bool> clearChallenge(String source, String host) async {
    if (host.isEmpty) return false;
    final result = await _call({
      'action': 'clearChallenge',
      'source': source,
      'host': host,
    });
    return result['cleared'] == true;
  }

  @override
  Future<bool> saveChallenge(
    String host,
    String cookie, {
    String userAgent = '',
  }) async {
    // 这一步以前只有基类的空实现，验证拿到的 cookie 从来没进过核心，
    // 于是「验证完成」之后模块照旧 403——表现就是验证了也没内容。
    if (host.isEmpty || cookie.isEmpty) return false;
    final result = await _call({
      'action': 'saveChallenge',
      'host': host,
      'cookie': cookie,
      'ua': userAgent,
    });
    if (result['saved'] != true) return false;
    return true;
  }
  @override
  Future<bool> setWebPage(String url, String body) async {
    if (url.isEmpty || body.isEmpty) return false;
    final result = await _call({
      'action': 'setWebPage',
      'pageUrl': url,
      'body': body,
    });
    return result['saved'] == true;
  }
  @override
  Future<List<String>> pendingWebPages() async {
    final result = await _call({'action': 'pendingWebPages'});
    return [
      for (final item in result['urls'] as List? ?? const [])
        if (item is String) item,
    ];
  }
  @override
  Future<List<String>> peekPendingWebPages() async {
    final result = await _call({'action': 'peekPendingWebPages'});
    return [
      for (final item in result['urls'] as List? ?? const [])
        if (item is String) item,
    ];
  }
  @override
  Future<bool> challengeReady(String host) async {
    final result = await _call({'action': 'challengeReady', 'host': host});
    return result['ready'] == true;
  }
  @override
  Future<String> blockedUrl(String host) async {
    final result = await _call({'action': 'blockedUrl', 'host': host});
    return result['url'] as String? ?? '';
  }
  @override
  Future<List<SourceModule>> modules() async {
    _adminPermission();
    final result = await _call({'action': 'modules'});
    return [
      for (final row in result['items'] as List? ?? const [])
        SourceModule.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<ModuleStore> moduleIndex() async {
    _adminPermission();
    final result = await _call({'action': 'moduleIndex'});
    return ModuleStore([
      for (final row in result['items'] as List? ?? const [])
        ModuleIndexEntry.fromJson(Map<String, dynamic>.from(row as Map)),
    ], warning: result['warning'] as String? ?? '');
  }

  @override
  Future<ModuleStore> personalModuleIndex() async {
    _adminPermission();
    final result = await _call({'action': 'personalModuleIndex'});
    return ModuleStore([
      for (final row in result['items'] as List? ?? const [])
        ModuleIndexEntry.fromJson(Map<String, dynamic>.from(row as Map)),
    ], warning: result['warning'] as String? ?? '');
  }

  @override
  Future<SourceModule> prepareModule({
    String file = '',
    String url = '',
    String indexed = '',
    bool bundled = false,
  }) async {
    _adminPermission();
    return SourceModule.fromJson(
      await _call({
        'action': 'prepareModule',
        'file': file,
        'url': url,
        'source': indexed,
        'bundled': bundled,
      }),
    );
  }

  @override
  Future<SourceModule> preparePersonalModule({String indexed = ''}) async {
    _adminPermission();
    return SourceModule.fromJson(
      await _call({
        'action': 'preparePersonalModule',
        'source': indexed,
      }),
    );
  }

  @override
  Future<String> installModule(String token) async {
    _adminPermission();
    final result = await _call({'action': 'installModule', 'token': token});
    _installSources(result['sources']);
    return result['source'] as String;
  }

  @override
  Future<void> uninstallModule(String id) async {
    _adminPermission();
    final result = await _call({'action': 'uninstallModule', 'source': id});
    _installSources(result['sources']);
  }

  @override
  Future<({String path, String name})> exportModules(List<String> ids) async {
    _adminPermission();
    final result = await _call({'action': 'exportModules', 'jobIds': ids});
    return (
      path: result['path'] as String? ?? '',
      name: result['name'] as String? ?? '',
    );
  }

  @override
  Map<String, int> missingSourceDownloads() {
    final counts = <String, int>{};
    for (final job in _downloadCache.$2) {
      final source = job.drama.source;
      if (!SourceSite.isAvailable(source)) {
        counts[source] = (counts[source] ?? 0) + 1;
      }
    }
    return counts;
  }

  @override
  Future<void> initialize() async {
    final directory = await getApplicationSupportDirectory();
    if (!background) {
      DiaryService.nativeLogPath = path.join(directory.path, 'logs', 'app.log');
    }
    final external = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : null;
    final build = await _call({
      'action': 'initialize',
      'directory': directory.path,
      'cache': (await getApplicationCacheDirectory()).path,
      if (external != null) 'downloads': path.join(external.path, 'downloads'),
    });
    _installSources(build['sources']);
    if (!background) await BackgroundDownloads.prepare();
    if (!background) {
      SystemProxyMonitor.start((value) async {
        await _call({'action': 'updateSystemProxy', 'systemProxy': value});
      });
    }
  }

  @override
  Future<List<CatalogCategory>> categories(
    String source, {
    bool force = false,
  }) async {
    final result = await _read('categories-$source', {
      'action': 'categories',
      'source': source,
      'force': force,
    });
    return [
      for (final row in result['items'] as List? ?? const [])
        CatalogCategory.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<CatalogPage> catalog(
    String source, {
    int page = 1,
    String query = '',
    String category = '',
    bool force = false,
  }) async => CatalogPage.fromJson(
    await _read(
      // scope 必须带 category：同一站点的所有分类原先共用 catalog-$source 一个
      // session，下拉刷新时 _refreshOtherFeeds 批量 reload 多个分类，后发请求
      // 会在 Go beginRead 里 cancel 掉先发的翻页请求 → context canceled。
      // 每个分类独立 session 后互不打断；搜索 scope 保持独立且不含 query
      // （query 可能含中文/空格，不满足 native session 字符集校验）。
      // category 也要清洗：Go 的 session 只收 [0-9a-zA-Z-_:.]，而分类 id 可能
      // 是中文/空格（local:xxx）或空（全部），直接拼接会让 beginRead 判「标记无效」。
      query.isNotEmpty
          ? 'catalog-$source-search'
          : 'catalog-$source-${_scopeKey(category)}',
      {
        'action': 'catalog',
        'source': source,
        'page': page,
        'query': query,
        'category': category,
        'force': force,
      },
    ),
  );
  @override
  Future<CatalogPage> cached(String source, {String category = ''}) async =>
      CatalogPage.fromJson(
        await _call({
          'action': 'cached',
          'source': source,
          'category': category,
        }),
      );
  @override
  Future<CatalogPage> authorCatalog(
    String source, {
    String author = '',
    String authorId = '',
    String authorUrl = '',
    int page = 1,
  }) async {
    _authorize(source);
    return CatalogPage.fromJson(
      await _read('author-$source-$authorId-$author', {
        'action': 'authorCatalog',
        'source': source,
        'author': author,
        'authorId': authorId,
        'authorUrl': authorUrl,
        'page': page,
      }),
    );
  }

  @override
  bool coverCached(Drama drama) =>
      _coverPaths.containsKey('${drama.id}\u0000${drama.cover}') ||
      _coverById.containsKey(drama.id);

  @override
  String? cachedCoverPath(Drama drama) =>
      _coverPaths['${drama.id}\u0000${drama.cover}'] ?? _coverById[drama.id];

  @override
  Future<String> cover(Drama drama, {bool force = false}) async {
    final key = '${drama.id}\u0000${drama.cover}';
    final known = force ? null : _coverPaths[key] ?? _coverById[drama.id];
    if (known != null) {
      _authorize(drama.source);
      if (await File(known).exists()) return _rememberCover(key, known);
      _coverPaths.remove(key);
      _coverById.remove(drama.id);
    }
    final epoch = access?.profileEpoch;
    final result = await _call({
      'action': 'cover',
      'drama': drama.toJson(),
      'force': force,
    });
    final file = result['path'] as String? ?? '';
    if (file.isEmpty) throw AppFailure('海报暂不可用');
    if (result['heic'] != true) return _rememberCover(key, file);
    final converted = await _coverDecoder.convert(
      file,
      () => _call({'action': 'prepareCover', 'drama': drama.toJson()}),
      force: force,
    );
    _authorize(drama.source);
    if (epoch != access?.profileEpoch) throw AppFailure('用户已切换，请重新操作');
    return _rememberCover(key, converted);
  }

  String _rememberCover(String key, String path) {
    _coverPaths.remove(key);
    _coverPaths[key] = path;
    if (_coverPaths.length > 2000) _coverPaths.remove(_coverPaths.keys.first);
    final id = key.split('\u0000').first;
    if (id.isNotEmpty) {
      _coverById.remove(id);
      _coverById[id] = path;
      if (_coverById.length > 2000) _coverById.remove(_coverById.keys.first);
    }
    return path;
  }

  @override
  Future<String> prefetchUrl(Drama drama) async {
    final result = await _call({
      'action': 'prefetchUrl',
      'drama': drama.toJson(),
    });
    final url = result['url'];
    return url is String ? url : '';
  }

  @override
  Future<String> prefetchListUrl(
    String source, {
    int page = 1,
    String query = '',
    String category = '',
  }) async {
    final result = await _call({
      'action': 'prefetchListUrl',
      'source': source,
      'page': page,
      'query': query,
      'category': category,
    });
    final url = result['url'];
    return url is String ? url : '';
  }

  @override
  Future<DramaDetail> detail(Drama drama) async => DramaDetail.fromJson(
    await _call({'action': 'detail', 'drama': drama.toJson()}),
  );

  @override
  Future<List<DramaSeason>> seasons(Drama drama) async {
    final result = await _call({'action': 'seasons', 'drama': drama.toJson()});
    return [
      for (final row in result['items'] as List? ?? const [])
        DramaSeason.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<QualityProbe> qualities(Drama drama, Episode episode) async =>
      QualityProbe.fromJson(
        await _read('qualities-${drama.id}-${episode.number}', {
          'action': 'qualities',
          'drama': drama.toJson(),
          'chapter': episode.raw,
          'index': episode.number,
        }),
      );

  @override
  Future<PlaybackPlan> resolve(
    Drama drama,
    Episode episode, {
    int quality = 0,
  }) async => PlaybackPlan.fromJson(
    await _call({
      'action': 'resolve',
      'drama': drama.toJson(),
      'chapter': episode.raw,
      'index': episode.number,
      'quality': quality,
      'sequence': ++_playbackSequence,
    }),
  );
  @override
  Future<PlaybackPlan> fallback(PlaybackPlan current) async =>
      PlaybackPlan.fromJson(
        await _call({
          'action': 'fallback',
          'session': current.session,
          'sequence': ++_playbackSequence,
        }),
      );
  @override
  Future<void> cancelPlayback() async {
    await _call({'action': 'cancelPlayback', 'sequence': ++_playbackSequence});
  }

  @override
  bool get supportsDownloads => access?.canDownload ?? true;

  @override
  Future<List<DownloadJob>> downloads() async {
    final result = await _call({
      'action': 'downloads',
      'since': _downloadCache.$1,
    });
    if (result['jobs'] case final List jobs) {
      _downloadCache = (
        result['fingerprint'] as String? ?? '',
        jobs
            .whereType<Map>()
            .map(
              (value) => DownloadJob.fromJson(Map<String, dynamic>.from(value)),
            )
            .toList(),
      );
    }
    final visible = _downloadCache.$2
        .where(
          (job) =>
              SourceSite.isAvailable(job.drama.source) &&
              (access == null || access!.allowsSource(job.drama.source)),
        )
        .toList();
    final previous = _visibleDownloads;
    if (visible.length == previous.length &&
        visible.indexed.every(
          (entry) => identical(entry.$2, previous[entry.$1]),
        )) {
      return previous;
    }
    return _visibleDownloads = List.unmodifiable(visible);
  }

  @override
  Future<int> enqueueDownloads(
    DramaDetail detail,
    List<Episode> episodes, {
    int quality = 0,
  }) async {
    _authorize(detail.drama.source, download: true);
    final epoch = access?.profileEpoch;
    await BackgroundDownloads.ensureStarted();
    if (epoch != access?.profileEpoch) throw AppFailure('用户已切换，请重新操作');
    final result = await _call({
      'action': 'enqueueDownloads',
      'drama': detail.drama.toJson(),
      'quality': quality,
      'entries': episodes
          .map((episode) => {'chapter': episode.raw, 'index': episode.number})
          .toList(),
    });
    return intValue(result['added']);
  }

  @override
  Future<int> updateDownloadCollection(
    DramaDetail detail,
    List<Episode> episodes, {
    int quality = 0,
  }) async {
    _authorize(detail.drama.source, download: true);
    final epoch = access?.profileEpoch;
    await BackgroundDownloads.ensureStarted();
    if (epoch != access?.profileEpoch) throw AppFailure('用户已切换，请重新操作');
    final result = await _call({
      'action': 'enqueueDownloads',
      'force': true,
      'drama': detail.drama.toJson(),
      'quality': quality,
      'entries': episodes
          .map((episode) => {'chapter': episode.raw, 'index': episode.number})
          .toList(),
    });
    return intValue(result['added']);
  }

  @override
  Future<DownloadBatchResult> controlDownloadBatch(
    String command,
    List<String> ids,
  ) async {
    _downloadPermission();
    final epoch = access?.profileEpoch;
    if (ids.isEmpty || ids.length > 500) throw AppFailure('每批请选择 1 至 500 个任务');
    final visible = (await downloads()).map((job) => job.id).toSet();
    if (ids.any((id) => !visible.contains(id))) {
      throw AppFailure('部分任务已删除或当前用户无权操作，请刷新');
    }
    if (command == 'resume') await BackgroundDownloads.ensureStarted();
    if (epoch != access?.profileEpoch) throw AppFailure('用户已切换，请重新操作');
    return DownloadBatchResult.fromJson(
      await _call({
        'action': 'controlDownloadBatch',
        'command': command,
        'jobIds': ids,
      }),
    );
  }

  @override
  Future<void> controlDownloads(String command, {String id = ''}) async {
    _downloadPermission();
    if (command == 'resume' || command == 'resumeAll') {
      await BackgroundDownloads.ensureStarted();
    }
    if (access != null && !access!.profile.admin) {
      final visible = await downloads();
      if (command == 'pauseAll' || command == 'resumeAll') {
        for (final job in visible.where(
          (job) => command == 'pauseAll' ? job.active : job.resumable,
        )) {
          await _call({
            'action': 'controlDownloads',
            'command': command == 'pauseAll' ? 'pause' : 'resume',
            'jobId': job.id,
          });
        }
        return;
      }
      if (!visible.any((job) => job.id == id)) {
        throw AppFailure('当前用户没有此下载任务权限');
      }
    }
    await _call({
      'action': 'controlDownloads',
      'command': command,
      'jobId': id,
    });
  }

  @override
  Future<void> eraseSourceDownloads(String source) async {
    _downloadPermission();
    await _call({'action': 'eraseSourceDownloads', 'source': source});
  }

  @override
  Future<DownloadConversion> beginConversion(String id) async {
    final result = await _call({'action': 'beginConversion', 'jobId': id});
    return (
      input: result['input'] as String? ?? '',
      key: result['key'] as String? ?? '',
      output: result['output'] as String? ?? '',
    );
  }

  @override
  Future<void> finishConversion(String id, String result) async {
    await _call({'action': 'finishConversion', 'jobId': id, 'command': result});
  }

  @override
  Future<PlaybackPlan?> localPlayback(Drama drama, Episode episode) async {
    final result = await _call({
      'action': 'localPlayback',
      'drama': drama.toJson(),
      'index': episode.number,
    });
    if ((result['url'] as String? ?? '').isEmpty) return null;
    return PlaybackPlan.fromJson(result);
  }

  @override
  Future<PlaybackPlan> resolveOnline(
    Drama drama,
    Episode episode, {
    int quality = 0,
  }) async => PlaybackPlan.fromJson(
    await _call({
      'action': 'resolve',
      'drama': drama.toJson(),
      'chapter': episode.raw,
      'index': episode.number,
      'quality': quality,
      'force': true,
      'sequence': ++_playbackSequence,
    }),
  );

  @override
  Future<void> release(String session) async {
    if (session.isEmpty) {
      return;
    }
    try {
      await _call({'action': 'release', 'session': session});
    } catch (_) {}
  }
}
