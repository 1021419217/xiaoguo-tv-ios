import 'app_device.dart';
import 'core_bridge.dart';

/// 把页面用「验证过的那台 WKWebView」抓回来，写进 Go 侧的页缓存。
///
/// Cloudflare 的放行绑在真 WebKit 的整条指纹上（TLS / HTTP2 / UA），Go 的
/// tls-client 模拟不出来；模块取页命中这份缓存就不用自己去闯 TLS 那一关。
/// 返回成功载入的页数。
Future<int> primeVerifyPages(
  AppRepository repository,
  Iterable<String> urls,
  String host,
) async {
  var primed = 0;
  for (final url in urls) {
    final pageHost = Uri.tryParse(url)?.host ?? host;
    final html = await AppDevice.webFetch(url, pageHost);
    if (html == null || html.isEmpty) continue;
    if (await repository.setWebPage(url, html)) primed++;
  }
  return primed;
}

/// 验证完成后第一次请求仍然失败时调用。
///
/// 失败的那次请求会被 host 层重新登记进待抓队列（当前分类 / 详情页往往不在
/// 验证前那一批里），把它们再抓一遍就能补上缺口。补进了页面返回 true，
/// 调用方据此再重试一次。
Future<bool> primePendingAfterFailure(
  AppRepository repository,
  String host,
) async {
  final pending = await repository.pendingWebPages();
  if (pending.isEmpty) return false;
  return await primeVerifyPages(repository, pending, host) > 0;
}

// 自动静默验证（autoVerifyIfNeeded）已按用户要求移除：
// 离屏 WebView 过挑战要 18~20 秒，期间界面无反馈，容易被当成软件卡死。
// 现在只保留手动「去验证」入口——用户主动点击后打开被拦页面完成验证。
