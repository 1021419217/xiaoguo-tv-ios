import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// 电脑端（Windows）人机验证：直接拉起系统自带的真实浏览器（Edge，其次 Chrome），
/// 用独立 profile + 本地 CDP 调试端口，做和 iOS WKWebView 等价的事：
/// 1. 打开目标站让 Cloudflare 挑战真正通过（必要时用户可在浏览器窗口里点一下）；
/// 2. 通过 CDP 读取该站 cookie（含 HttpOnly 的 cf_clearance）与 navigator.userAgent；
/// 3. 需要抓页面 HTML 时让同一浏览器导航过去，取 document 的 outerHTML 写进页缓存。
///
/// iOS 的 WKWebView 挑战只在 AppDelegate.swift 实现；Android/Windows 原先直接返回 null，
/// 导致 91porn 在电脑端登录/播放永远失败。这里给 Windows 补上真实浏览器通道。
class WindowsBrowserChallenge {
  WindowsBrowserChallenge._();

  static final WindowsBrowserChallenge instance = WindowsBrowserChallenge._();

  /// 固定端口：应用重启后若上次拉起的浏览器还开着，直接复用同一个实例/profile。
  static const _port = 9337;
  static const _base = 'http://127.0.0.1:$_port';

  Process? _process;
  WebSocket? _ws;
  int? _windowId;
  int _nextId = 0;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  Future<void>? _connecting;
  StreamSubscription<dynamic>? _wsSub;

  static const _challengeTitles = [
    'just a moment',
    '请稍候',
    'attention required',
    'cloudflare',
    'checking your browser',
    'verify you are human',
    'ddos-guard',
  ];

  bool _looksLikeChallenge(String title) {
    final lower = title.trim().toLowerCase();
    if (lower.isEmpty) return true;
    return _challengeTitles.any(lower.contains);
  }

  Future<String?> _findBrowser() async {
    final env = Platform.environment;
    final pf = env['PROGRAMFILES'] ?? r'C:\Program Files';
    final pf86 = env['PROGRAMFILES(X86)'] ?? r'C:\Program Files (x86)';
    final local = env['LOCALAPPDATA'] ?? '';
    final candidates = <String>[
      path.join(pf86, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      path.join(pf, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      if (local.isNotEmpty)
        path.join(local, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      path.join(pf, 'Google', 'Chrome', 'Application', 'chrome.exe'),
      path.join(pf86, 'Google', 'Chrome', 'Application', 'chrome.exe'),
      if (local.isNotEmpty)
        path.join(local, 'Google', 'Chrome', 'Application', 'chrome.exe'),
    ];
    for (final candidate in candidates) {
      if (await File(candidate).exists()) return candidate;
    }
    return null;
  }

  Future<Map<String, dynamic>?> _getJson(String endpoint) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.getUrl(Uri.parse('$_base$endpoint'));
      final response = await request.close().timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;
      final text = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<List<dynamic>?> _listTargets() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.getUrl(Uri.parse('$_base/json/list'));
      final response = await request.close().timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;
      final text = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(text);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _connect() async {
    if (_ws != null && _ws!.readyState == WebSocket.open) return true;
    final targets = await _listTargets();
    if (targets == null) return false;
    Map<String, dynamic>? pageTarget;
    for (final item in targets) {
      if (item is Map && item['type'] == 'page' && item['webSocketDebuggerUrl'] is String) {
        pageTarget = Map<String, dynamic>.from(item);
        if ((item['url'] as String? ?? '').isNotEmpty) break;
      }
    }
    if (pageTarget == null) return false;
    try {
      final socket = await WebSocket.connect(pageTarget['webSocketDebuggerUrl'] as String)
          .timeout(const Duration(seconds: 5));
      _ws = socket;
      _wsSub = socket.listen(
        (data) {
          try {
            final map = jsonDecode(data as String) as Map<String, dynamic>;
            final id = map['id'];
            if (id is int) {
              final completer = _pending.remove(id);
              if (completer != null && !completer.isCompleted) completer.complete(map);
            }
          } catch (_) {}
        },
        onDone: () {
          _ws = null;
          _windowId = null;
        },
        onError: (_) {
          _ws = null;
          _windowId = null;
        },
      );
      unawaited(_cdp('Page.enable').catchError((_) => <String, dynamic>{}));
      unawaited(_cdp('Runtime.enable').catchError((_) => <String, dynamic>{}));
      unawaited(_cdp('Network.enable').catchError((_) => <String, dynamic>{}));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _ensure() async {
    if (_ws != null && _ws!.readyState == WebSocket.open) return;
    if (_connecting != null) return _connecting;
    _connecting = _ensureInner();
    try {
      await _connecting;
    } finally {
      _connecting = null;
    }
  }

  Future<void> _ensureInner() async {
    if (await _connect()) return;
    final browser = await _findBrowser();
    if (browser == null) {
      throw StateError('没有找到 Microsoft Edge 或 Chrome，无法完成人机验证');
    }
    final support = await getApplicationSupportDirectory();
    final profile = path.join(support.path, 'browser-verify');
    await Directory(profile).create(recursive: true);
    final process = await Process.start(browser, [
      '--remote-debugging-port=$_port',
      '--remote-debugging-address=127.0.0.1',
      '--remote-allow-origins=*',
      '--user-data-dir=$profile',
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-features=msEdgeFirstRunExperience,msEdgeSidebarV2',
      '--disable-background-mode',
      '--window-size=1120,780',
      // 默认落在屏幕外：抓页（webFetch）全程不可见，不再每开一个新视频就弹浏览器窗口；
      // 只有手动「去验证」时才用 CDP 把窗口临时挪回屏幕内。
      '--window-position=-32000,-32000',
      // 窗口在屏外/失焦时也保持全速，避免隐藏抓页被节流拖到超时。
      '--disable-background-timer-throttling',
      '--disable-backgrounding-occluded-windows',
      '--disable-renderer-backgrounding',
      '--app=about:blank',
    ]);
    _process = process;
    unawaited(process.stdout.drain<void>().catchError((_) {}));
    unawaited(process.stderr.drain<void>().catchError((_) {}));
    // 等调试端口就绪（首次创建 profile 会慢一些）。
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    while (DateTime.now().isBefore(deadline)) {
      if (await _connect()) return;
      await Future.delayed(const Duration(milliseconds: 400));
    }
    throw StateError('浏览器启动超时，请重试');
  }

  Future<int?> _windowIdValue() async {
    if (_windowId != null) return _windowId;
    try {
      final result = await _cdp('Browser.getWindowForTarget');
      final id = result['windowId'];
      if (id is int) {
        _windowId = id;
        return id;
      }
    } catch (_) {}
    return null;
  }

  /// 抓页时浏览器窗口全程待在屏幕外（用户看不到任何窗口弹出）；
  /// 手动「去验证」时再临时挪回屏幕内，让用户能看清页面、必要时点一下挑战。
  Future<void> _setWindowVisible(bool visible) async {
    try {
      final windowId = await _windowIdValue();
      if (windowId == null) return;
      if (visible) {
        await _cdp('Browser.setWindowBounds', {
          'windowId': windowId,
          'bounds': {'windowState': 'normal'},
        });
        await _cdp('Browser.setWindowBounds', {
          'windowId': windowId,
          'bounds': {'left': 120, 'top': 100, 'width': 1120, 'height': 780},
        });
      } else {
        await _cdp('Browser.setWindowBounds', {
          'windowId': windowId,
          'bounds': {
            'left': -32000,
            'top': -32000,
            'width': 1120,
            'height': 780,
          },
        });
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _cdp(
    String method, [
    Map<String, dynamic>? params,
  ]) async {
    final socket = _ws;
    if (socket == null) throw StateError('浏览器未连接');
    final id = ++_nextId;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    socket.add(jsonEncode({
      'id': id,
      'method': method,
      if (params != null) 'params': params,
    }));
    final response = await completer.future.timeout(const Duration(seconds: 40));
    if (response['error'] != null) {
      throw StateError('$method: ${response['error']}');
    }
    final result = response['result'];
    return result is Map<String, dynamic> ? result : <String, dynamic>{};
  }

  Future<String> _evalString(String expression) async {
    final result = await _cdp('Runtime.evaluate', {
      'expression': expression,
      'returnByValue': true,
      'awaitPromise': true,
    });
    final value = (result['result'] as Map?)?['value'];
    return value is String ? value : '';
  }

  Future<Map<String, String>> _cookies(String host) async {
    final result = await _cdp('Network.getCookies', {
      'urls': ['https://$host/', 'http://$host/'],
    });
    final cookies = result['cookies'];
    final out = <String, String>{};
    if (cookies is List) {
      for (final item in cookies) {
        if (item is! Map) continue;
        final name = item['name'];
        final value = item['value'];
        final domain = (item['domain'] as String? ?? '').toLowerCase();
        if (name is! String || value is! String) continue;
        final bare = domain.startsWith('.') ? domain.substring(1) : domain;
        if (bare.isEmpty || host == bare || host.endsWith('.$bare')) {
          out[name] = value;
        }
      }
    }
    return out;
  }

  /// 打开真实浏览器过 Cloudflare 挑战，返回整站 cookie 串与 UA；超时/失败返回 null。
  Future<({String cookie, String userAgent})?> solve(String url, String host) async {
    try {
      await _ensure();
      // 手动验证：临时把窗口挪回屏幕，用户能看到页面（必要时可点一下 CF 挑战）。
      await _setWindowVisible(true);
      await _cdp('Page.navigate', {'url': url});
      final deadline = DateTime.now().add(const Duration(minutes: 4));
      while (DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(seconds: 2));
        try {
          final title = await _evalString('document.title');
          final cookies = await _cookies(host);
          final clearance = cookies['cf_clearance'];
          if ((clearance == null || clearance.isEmpty) || _looksLikeChallenge(title)) {
            continue;
          }
          final ready = await _evalString('document.readyState');
          if (ready != 'complete') continue;
          final userAgent = await _evalString('navigator.userAgent');
          final cookie = cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
          if (cookie.isNotEmpty && userAgent.isNotEmpty) {
            return (cookie: cookie, userAgent: userAgent);
          }
        } catch (_) {
          // 页面跳转中执行 JS 可能短暂报错，继续等。
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await _setWindowVisible(false);
    }
  }

  /// 用同一台浏览器打开 url 并取渲染后的 HTML（与验证同 profile、同 cookie、同指纹）。
  /// 全程在屏幕外进行：用户不会看到浏览器窗口，每开一个新视频也能静默加载。
  Future<String?> fetch(String url, String host) async {
    try {
      await _ensure();
      await _setWindowVisible(false);
      await _cdp('Page.navigate', {'url': url});
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(milliseconds: 800));
        try {
          final ready = await _evalString('document.readyState');
          final title = await _evalString('document.title');
          if (ready != 'complete' || _looksLikeChallenge(title)) continue;
          final html = await _evalString('document.documentElement.outerHTML');
          if (html.isNotEmpty) return html;
        } catch (_) {}
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    final socket = _ws;
    _ws = null;
    await _wsSub?.cancel();
    await socket?.close();
    _process = null;
  }
}
