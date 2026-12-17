import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core_bridge.dart';
import 'live_models.dart';

/// 直播源域名别名：旧包 / 外置配置里可能残留已失效的域名（少一个字母），
/// 请求发出前统一纠正到仍在服务的地址，避免整源因为这些历史域名连不上。
/// 键里不带 scheme/port，只要 host 命中就替换，path 原样保留。
const liveHostAliases = <String, String>{
  'api.vipmiss.com': 'api.vipmisss.com',
};

/// 按别名表纠正 host。命不中时原样返回。
Uri normalizeLiveUri(Uri uri) {
  final alias = liveHostAliases[uri.host.toLowerCase()];
  return alias == null ? uri : uri.replace(host: alias);
}

const liveRequestTimeout = Duration(seconds: 14);

/// 线路预检超时。比正常请求短得多：预检只为排序，慢线路按「不可用」处理，
/// 不能让用户停在列表页等一条 14 秒的超时。
const liveRouteProbeTimeout = Duration(seconds: 4);
const _maxLiveBytes = 8 << 20;
const _deviceInfo = '{"t":"webPc","v":"1.0","ui":"0","ck":{"sessKeyAsp":""}}';

String get liveDeviceInfo => _deviceInfo;

class LiveHttp {
  LiveHttp();

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  final Map<String, String> _cookies = {};

  void close() => _client.close(force: true);

  Future<String> get(String url, {Map<String, String> headers = const {}}) =>
      _send(url, method: 'GET', headers: headers);

  Future<String> postForm(
    String url,
    String body, {
    Map<String, String> headers = const {},
  }) => _send(url, method: 'POST', body: body, headers: headers);

  Future<String> postJson(
    String url,
    Object body, {
    Map<String, String> headers = const {},
  }) => _send(
    url,
    method: 'POST',
    body: jsonEncode(body),
    contentType: 'application/json',
    headers: headers,
  );

  Future<String> _send(
    String url, {
    required String method,
    String body = '',
    String contentType = '',
    Map<String, String> headers = const {},
    Duration timeout = liveRequestTimeout,
  }) async {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw AppFailure('直播源地址无效');
    }
    // 纠正历史失效域名后再发请求（见 liveHostAliases）。
    final uri = normalizeLiveUri(parsed);
    try {
      final request = method == 'POST'
          ? await _client.postUrl(uri).timeout(timeout)
          : await _client.getUrl(uri).timeout(timeout);
      request.followRedirects = true;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        headers['User-Agent'] ?? liveUserAgent,
      );
      if (_cookies.isNotEmpty) {
        request.headers.set(
          HttpHeaders.cookieHeader,
          _cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        );
      }
      headers.forEach((key, value) {
        final name = key.toLowerCase();
        if (name == 'user-agent' || name == 'cookie' || value.isEmpty) return;
        request.headers.set(key, value);
      });
      if (method == 'POST') {
        request.headers.contentType = ContentType.parse(
          contentType.isEmpty
              ? 'application/x-www-form-urlencoded; charset=UTF-8'
              : contentType,
        );
        request.write(body);
      }
      final response = await request.close().timeout(timeout);
      _rememberCookies(response);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw AppFailure('直播源返回 ${response.statusCode}');
      }
      return _decode(await _collect(response).timeout(timeout));
    } on AppFailure {
      rethrow;
    } on TimeoutException {
      throw AppFailure('直播源连接超时');
    } on HandshakeException {
      throw AppFailure('直播源证书校验失败');
    } on SocketException {
      throw AppFailure('无法连接直播源');
    } on HttpException {
      // 典型场景：源站在 header 收齐前就断开连接。原文是英文 HttpException，
      // 直接透传给用户很难看懂，这里统一成中文提示。
      throw AppFailure('直播源连接中断，请稍后重试');
    } on FormatException {
      throw AppFailure('直播源返回的内容无法识别');
    }
  }

  void _rememberCookies(HttpClientResponse response) {
    final values = response.headers[HttpHeaders.setCookieHeader];
    if (values == null) return;
    for (final value in values) {
      final at = value.indexOf('=');
      if (at <= 0) continue;
      final name = value.substring(0, at).trim();
      if (name.isEmpty) continue;
      final semi = value.indexOf(';');
      final raw = semi < 0
          ? value.substring(at + 1)
          : value.substring(at + 1, semi);
      _cookies[name] = raw.trim();
    }
  }

  static Future<Uint8List> _collect(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > _maxLiveBytes) {
        throw AppFailure('直播源返回的数据过大');
      }
    }
    return builder.takeBytes();
  }

  static String _decode(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}
