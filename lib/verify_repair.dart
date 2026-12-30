import 'app_device.dart';
import 'core_bridge.dart';
import 'models.dart';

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
    // 抓回来的还是挑战页就不写缓存：说明那台 WebView 的通行 cookie 已失效，
    // 写进去只会让模块命中一份坏页。留给用户手动验证。
    if (_looksLikeChallenge(html)) continue;
    if (await repository.setWebPage(url, html)) primed++;
  }
  return primed;
}

/// 列表/搜索页取页前预抓（对标 iDuanJu「全程用验证过的 WebView 取页」）。
///
/// p91 这类站的列表页/搜索页走 Go 客户端会被 Cloudflare 拦，表现成「翻页要
/// 人机验证」「搜索一片空白」。详情页已有 prefetchPage 走已验证 WebView，
/// 这里把同一条路扩展给列表/搜索：先问模块要本页 URL，再用 WebView 抓进
/// 页缓存。模块随后 catalog() 里的 host.fetch 直接命中，不再发 Go 请求。
///
/// 和 [prefetchPage] 一样只在站点已有通行 cookie 时才预抓：否则 WebView 抓回
/// 的还是挑战页，白等几秒。模块不支持预抓（URL 为空）时直接跳过，行为不变。
/// 预抓是加速手段，任何异常都不能挡住正常加载。
Future<void> prefetchCatalogPage(
  AppRepository repository,
  String source, {
  int page = 1,
  String query = '',
  String category = '',
}) async {
  try {
    final url = await repository.prefetchListUrl(
      source, page: page, query: query, category: category,
    );
    if (url.isEmpty) return;
    final site = SourceSite.byId(source);
    final host = Uri.tryParse(site?.baseUrl ?? '')?.host ?? '';
    if (host.isEmpty) return;
    await prefetchPage(repository, url, host);
  } catch (_) {
    // 预抓失败不影响主流程，catalog() 仍按原路径加载。
  }
}

/// 取页前预抓：在调用 detail/resolve 之前，把模块即将请求的那个 URL 用
/// 已验证的 WebView 抓进页缓存。这样模块的 host.fetch 直接命中缓存，根本
/// 不会发出会被 Cloudflare 拦的 Go 请求——不依赖「失败后补抓」的时序赛跑。
///
/// 只有该站已经有通行 cookie 时才值得预抓：否则 WebView 抓回来的还是挑战页，
/// 白等几秒。模块不支持预抓（prefetchUrl 返回空）时直接跳过。
/// 返回是否成功把一个真页面写进了缓存。
Future<bool> prefetchPage(
  AppRepository repository,
  String url,
  String host,
) async {
  if (url.isEmpty || host.isEmpty) return false;
  final ready = await repository.challengeReady(host);
  if (!ready) return false;
  final primed = await primeVerifyPages(repository, [url], host);
  return primed > 0;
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

/// 静默补抓：**不弹验证、不打扰用户**，直接用上次验证过的那台 WebView
/// 把被拦截的页面重新抓回来写进页缓存，调用方重试即可命中缓存。
///
/// 这是「验证一次能管很多天」的关键。站点过了验证、cookie 也存下来了，但
/// Go 客户端的 TLS 指纹和真 WebKit 对不上，站点照样 403 —— 以前只能再弹一次
/// 「去验证」。iDuanJu 的做法是全程都用那台验证过的 WebView 发请求，所以永
/// 远不会再被拦；这里在同步 FFI 架构下的等价做法就是：失败后用同一台 WebView
/// 补抓页面，让模块下次取页直接命中缓存。
///
/// 用 peek（只读）而不是 take：不能把待抓队列里留给「人工验证」的那批抢走。
///
/// 两道保险，避免拖慢界面：一次最多补 3 个页面（串行 webFetch 每个要几秒）；
/// 一次没补到内容就冷却 60 秒，别让 cookie 真失效时每次打开详情都白跑一遍。
DateTime? _silentFailAt;

String _repairHostKey(String raw) {
  final h = Uri.tryParse(raw)?.host.toLowerCase() ?? '';
  return h.startsWith('www.') ? h.substring(4) : h;
}

Future<bool> silentRepair(AppRepository repository, String host) async {
  final now = DateTime.now();
  final failedAt = _silentFailAt;
  if (failedAt != null && now.difference(failedAt).inSeconds < 60) {
    return false;
  }
  // 只补抓同 host 的待抓页：全局 pending 队列里混着其它站点的 URL，
  // 旧版 take(3) 会把 xnxx 等无关站点一起重抓，白等几十秒还污染缓存。
  final key = _repairHostKey(host);
  final pending = (await repository.peekPendingWebPages())
      .where((u) => _repairHostKey(u) == key)
      .toList();
  if (pending.isEmpty) return false;
  final primed = await primeVerifyPages(repository, pending.take(3), host);
  if (primed == 0) {
    _silentFailAt = DateTime.now();
    return false;
  }
  _silentFailAt = null;
  return true;
}

/// 粗判一段 HTML 是不是 Cloudflare 挑战页（只在页面前 8000 字内找）。
///
/// 绝不能把 challenge-platform 单独当判据：Cloudflare 会在**正常通过的页面**
/// 尾部自动注入 /cdn-cgi/challenge-platform/scripts/jsd/main.js，几乎所有过
/// CF 的站都有。之前列进来，导致 WebView 验证后抓回的正常分类页被误判成挑战
/// 页、拒绝写入 Go 页缓存 → 缓存永远不命中 → 每滑到一个新分类就又要验证。
/// 与 native/core 的 looksLikeChallengeBody / catalogLooksChallenged 同口径。
bool _looksLikeChallenge(String html) {
  final head = html.length > 8000 ? html.substring(0, 8000) : html;
  final lower = head.toLowerCase();
  // Cloudflare JS challenge 空壳页（missav 等站偶发）：整页压缩混淆 JS，没有
  // 任何内容标签和文字挑战特征。判据只看结构——与 native 的 looksLikeJSChallengeShell
  // 同口径，避免把空壳当正常页写进缓存（那样会越修越坏）。
  if (_looksLikeJSChallengeShell(lower)) return true;
  if (lower.contains('just a moment') ||
      lower.contains('cf_chl_opt') ||
      lower.contains('cf-chl-opt') ||
      lower.contains('attention required') ||
      lower.contains('challenge-form') ||
      lower.contains('challenge-running') ||
      lower.contains('checking your browser') ||
      lower.contains('verifying you are human')) {
    return true;
  }
  // 「请稍候/請稍候」正常加载提示也可能出现，必须同时带 cf- 标记才算挑战。
  return (lower.contains('请稍候') || lower.contains('請稍候')) &&
      lower.contains('cf-');
}

/// 识别 Cloudflare JS 挑战空壳页：前 8000 字密集出现 _0xXXXX( 混淆函数，且
/// 完全没有内容标签。与 native/core 的 looksLikeJSChallengeShell 同口径。
bool _looksLikeJSChallengeShell(String lowerHead) {
  for (final tag in [
    '<title', '<h1', '<h2', 'og:title', 'twitter:title',
    '<article', '<video', '<div', '<li', '<p>',
  ]) {
    if (lowerHead.contains(tag)) return false;
  }
  final matches = RegExp(r'_0x[0-9a-f]{4,}\(').allMatches(lowerHead);
  return matches.length >= 8;
}

// 自动静默验证（autoVerifyIfNeeded）已按用户要求移除：
// 离屏 WebView 过挑战要 18~20 秒，期间界面无反馈，容易被当成软件卡死。
// 现在只保留手动「去验证」入口——用户主动点击后打开被拦页面完成验证。
