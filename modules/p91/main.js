// 91porn（91视频）站源模块 · 小果影视 / 红果鉴 模块 API 1
//
// 站点结构（纯 PHP，服务端渲染）：
//   首页最新  /v.php?next=watch
//   分类列表  /v.php?category=<code>&page=N     （24 条/页）
//   搜索      /search_result.php?search_id=<关键词>&search_type=search_videos
//             第 2 页起要换成站点回发的数字 search_id 令牌，不能用原始关键词
//   详情      /view_video.php?viewkey=<20 位 hex>
//   播放地址  详情页里是 document.write(strencode2("...")) 编码的，另有 <source> 明文备用
//
// 模块限制：exports 里的函数必须同步（不能 async），host.fetch 也是同步的。

const SITE = 'https://www.91porn.com';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

// 站点登录态。
// 91porn 现在对游客做了限制：最新视频仅登录用户可看，游客只能看 7 天前的。
// App 的「去验证」WebView 里点「完成」时会把整站 cookie 全量存下来（复用它过
// 人机验证的那条链路），这里读出来带给每个请求，就等于以登录用户身份浏览。
// 没登录时返回空串，照常走游客模式（能看 7 天前的，不会报错）。
// 注意同时要带上解登录时的真实 UA：站点把会话和 UA 绑在一起，UA 一换就变成未登录。
function cookieOf() {
  try {
    return String(host.challengeCookie('91porn.com') || '');
  } catch (e) {
    return '';
  }
}

function uaOf() {
  try {
    return String(host.challengeUA('91porn.com') || '') || UA;
  } catch (e) {
    return UA;
  }
}

// c= 是站点会话级校验令牌：同一张列表页里所有视频共用它（实测 24 条里只有个别
// 多一个前缀字母），详情 /view_video.php 必须带上才返回真页面（实测 4.1 万字符），
// 裸 viewkey 只会拿到 200 空壳（真内容被 HTML 注释包住，约 9 千字符）或 403 挑战页。
//
// 关键：以前把「带 c= 的完整链接」存在进程内存 cache（page:key）里，杀后台 /
// App 重启后内存清空，详情就退回裸链接 → 空壳 → 英文标题 + 一直重试。
// 这里把令牌本身存进**持久化 state**（不是内存），杀后台也不丢，这就是
// 「验证一次管很多天」的基础。令牌变化时（站点换会话）才写，避免每次列表都落盘。
function csrfOf() {
  try { return String(host.loadState('csrfToken') || ''); } catch (e) { return ''; }
}
function saveCsrf(html) {
  try {
    const m = String(html || '').match(/[?&]c=([0-9A-Za-z_\-]{16,})/);
    if (!m || !m[1]) return '';
    if (m[1] !== csrfOf()) host.saveState('csrfToken', m[1]);
    return m[1];
  } catch (e) { return ''; }
}

// 判断页面是不是「游客只能看 7 天前」的限制页。
// 只认站点自己那句限制语，**绝不能**匹配「登录」「注册」这类通用词——
// 正常详情页的导航栏也有登录/注册链接，宽泛匹配会把正常页面误判成需要登录，
// 于是每次请求都抛错、界面反复弹「去验证」，表现成「无限让人验证」。
function isLoginLimited(html) {
  const text = String(html || '');
  // 站点文案会变：早期是「游客可以观看 7 天前」，2026-12 实测已改成
  // 「游客可以观看 10 天前的视频」，旧的写死 7 的正则完全匹配不上，
  // 于是登录墙被当成正常页、解析不到播放器就静默"播不了"。用通用数字匹配兜住。
  return /仅限登录用户观看|僅限登錄用戶觀看|游客(?:可以|可)观看\s*\d+\s*天前|遊客(?:可以|可)觀看\s*\d+\s*天前/.test(text);
}

// 判定为限制页时抛错。文案带「人机验证」是为了让 App 显示「去验证」按钮，
// 用户点进去在 WebView 里登录一次，cookie 就会长期保存下来。
// 同时记一条诊断日志，带上「这次有没有拿到 cookie」，方便判断登录态有没有生效。
function requireLogin(html, where) {
  if (!isLoginLimited(html)) return;
  let hasCookie = false;
  try {
    hasCookie = cookieOf() !== '';
  } catch (e) { /* 忽略 */ }
  try {
    host.log('91porn 判定需要登录（' + where + '），本次请求带 cookie：' + (hasCookie ? '是' : '否'));
  } catch (e) { /* 忽略 */ }
  throw new Error(
    '91porn 最新视频仅限登录用户观看，需要人机验证式登录：请点「去验证」，在打开的页面里登录 91porn 账号后点「完成」，之后就能正常观看。'
  );
}

const CATEGORIES = [
  { id: 'watch', name: '首页最新' },
  { id: 'hd', name: '高清' },
  { id: 'rf', name: '最近加精' },
  { id: 'ori', name: '91原创' },
  { id: 'hot', name: '当前最热' },
  { id: 'top', name: '本月最热' },
  { id: 'tf', name: '本月收藏' },
  { id: 'mf', name: '收藏最多' },
  { id: 'long', name: '10分钟以上' },
  { id: 'longer', name: '20分钟以上' },
  { id: 'md', name: '本月讨论' }
];

function clean(s) {
  return String(s == null ? '' : s)
    .replace(/<[^>]*>/g, '')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ')
    .replace(/&#x([0-9a-f]+);/gi, function (_m, h) { return String.fromCharCode(parseInt(h, 16)); })
    .replace(/&#(\d+);/g, function (_m, d) { return String.fromCharCode(parseInt(d, 10)); })
    .trim();
}

// 200 但正文其实是 Cloudflare 挑战页（少见，但会让人误以为「页面正常却没内容」）。
// 只看前 8000 字符，避免把正常页面尾部的 challenge-platform 脚本当成挑战。
function looksBlocked(html) {
  const head = String(html || '').slice(0, 8000).toLowerCase();
  return head.indexOf('just a moment') >= 0 ||
    head.indexOf('cf-chl-opt') >= 0 ||
    head.indexOf('cf_chl_opt') >= 0 ||
    head.indexOf('checking your browser') >= 0 ||
    head.indexOf('attention required') >= 0;
}

function get(path) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  const headers = {
    'User-Agent': uaOf(),
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    'Referer': SITE + '/'
  };
  // 登录后带上会话 cookie，游客为空则不带（站点按游客处理，只给 7 天前的）。
  const cookie = cookieOf();
  if (cookie) headers['Cookie'] = cookie;
  // 站点/宿主偶发返回 200 但正文为空（实测 08:50:58~08:51:04 连着 6 秒 len=0，
  // 过几秒自己恢复）。原来只重试 2 次共 0.9 秒，撞上 6 秒空窗就返回 ''，
  // 上层据此报「视频已下架」或搜索页报「没有找到」。改为 6 次递增间隔
  // （0.4+0.8+1.2+1.6+2.0=6 秒，覆盖实测空窗），6 次全空才登记给 WebView
  // 补抓队列；403/429/503 是真挑战，不重试。
  let body = '';
  for (let attempt = 1; attempt <= 6; attempt++) {
    if (attempt > 1) {
      try { host.log('91porn 空响应重试 ' + (attempt - 1) + '/5：' + path); } catch (e) { /* 忽略 */ }
      host.sleep(400 * (attempt - 1));
    }
    const res = host.fetch({
      method: 'GET',
      url: url,
      timeoutMs: 20000,
      headers: headers
    });
    if (res.status < 200 || res.status >= 300) {
      // 403/429/503 基本都是 Cloudflare 挑战。文案必须带「人机验证」，
      // 否则 App 只显示一条普通错误、不给「去验证」入口，用户只能干看着。
      if (res.status === 403 || res.status === 429 || res.status === 503) {
        throw new Error(
          '91porn 返回 HTTP ' + res.status + '，需要人机验证：请点「去验证」在应用内通过后重试（已带 cookie：' + (cookieOf() ? '是' : '否') + '）'
        );
      }
      throw new Error('91porn 返回 HTTP ' + res.status + '（' + path + '）');
    }
    body = res.body || '';
    if (body.length > 0) return body;
  }
  // 只有 6 次全空才登记补抓，成功后不往待抓队列里留垃圾 URL
  askWebView(url);
  return body;
}

// 列表页每张卡是一个 <a href="...viewkey=KEY..."> 块，里面依次是
//   <div id="playvthumb_<视频id>"><img src=".../thumb/<视频id>.jpg"> <span class="duration">…
//   <span class="video-title …">标题</span>
// 注意：同一个 viewkey 在页面里会出现多次（关系推荐、data-* 等），
// 按 viewkey 切区间会把别的卡的图配给这张卡的 key（实测 6 张里错 3 张），
// 所以必须按 <a>…</a> 整块解析，并按缩略图 id 去重。
// 列表页每张卡是一个 <div class="col-xs-12 col-sm-4 …"> 容器，容器里才是
//   <a href="…viewkey=KEY…"> + <div id="playvthumb_<视频id>"> + <img …/thumb/<视频id>.jpg> + 标题
// 注意：页面里 viewkey 出现次数远多于卡片数（推荐位/重复链接），
// 按 viewkey 或按 <a> 切都会把相邻卡片的封面配错（实测 6 张错 3 张），
// 唯一稳定的做法是**按卡片容器切**，容器内的 key ↔ 视频 id 才是对的。
function parseCards(html) {
  const out = [];
  const seen = {};
  // 每次解析列表都顺手把会话令牌存进持久化 state：这是详情页重建带 c= 链接的
  // 唯一来源。杀后台后内存缓存全丢，靠它就能瞬间恢复，不必重新人机验证。
  saveCsrf(html);
  const parts = html.split(/<div class="col-xs-12[^"]*">/);
  for (let i = 1; i < parts.length; i++) {
    const seg = parts[i];
    const key = (seg.match(/viewkey=([0-9a-f]{12,32})/) || [])[1] || '';
    // 站点 2026-12 起：详情页必须带列表页给出的 c= 校验参数，
    // 裸 viewkey 会被 Cloudflare 直接 403（实测：裸链接 403 / 带 c= 200）。
    // 把卡片里的完整链接记下来，点进详情时优先用它。
    const rawHref = (seg.match(/href="([^"]*view_video\.php[^"]*)"/i) || [])[1] || '';
    const cardUrl = rawHref.replace(/&amp;/g, '&').replace(/^\/\//, 'https://');
    if (key && cardUrl) {
      try { host.cacheSet('page:' + key, cardUrl, 12 * 60 * 60 * 1000); } catch (e) { /* 忽略 */ }
    }
    const vid = (seg.match(/playvthumb_(\d+)/) || [])[1] || '';
    // 2026-11 站点改版：标题从 <span class="video-title"> 挪到 <i class="vci">，
    // 两个选择器都保留，旧页面回退也能解析。
    const t = seg.match(/class="vci"[^>]*>([\s\S]*?)<\/i>/) ||
      seg.match(/class="video-title[^"]*"[^>]*>([\s\S]*?)<\/span>/) ||
      seg.match(/<bdi[^>]*>([\s\S]*?)<\/bdi>/) ||
      seg.match(/<div[^>]*class="(?![^"]*(?:duration|thumb-overlay|hd-text-icon))[^"]*"[^>]*>\s*([^<>]{4,200})\s*<\/div>\s*<\/a>/);
    const title = t ? clean(t[1]) : '';
    if (!key || !title) continue;
    const dedupe = vid || key;
    if (seen[dedupe]) continue;
    seen[dedupe] = 1;

    const img = seg.match(/<img[^>]+src="([^"]+)"/);
    const dur = seg.match(/class="duration"[^>]*>([^<]+)</);
    // 清晰度角标：<div class="hd-text-icon">HD</div>
    const hd = seg.match(/class="hd-text-icon"[^>]*>([^<]{1,12})</);
    // 原创标记：<div class="original-text-icon">91</div>，站点上表示 UP 自摄
    const tags = [];
    if (/class="original-text-icon"/.test(seg)) tags.push('原创');
    out.push({
      sourceId: key,
      title: title,
      cover: img ? img[1] : '',
      durationText: dur ? clean(dur[1]) : '',
      badge: hd ? clean(hd[1]) : '',
      tags: tags
    });
  }
  return out;
}

function listPath(category, page) {
  const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
  let path;
  if (!category || category === 'watch') path = '/v.php?next=watch';
  else path = '/v.php?category=' + encodeURIComponent(category);
  if (n > 1) path += (path.indexOf('?') >= 0 ? '&' : '?') + 'page=' + n;
  return path;
}

// 91porn 2026-11 起对详情页做了 HTML 混淆（<title>/<h1> 为空，
// 真实文本拆进 data-xxxxx 属性由 JS 重组）。所以这里经常只能拿到站名或空串，
// 统一归零，交给 App 用列表页的标题兜底（Drama.merge 里 fresh.title 为空时保留原值）。
const SITE_TITLES = ['91porn', '91 porn', '91porn.com', '91porn.com - free'];
// h1 兜底会取到 "Free video" —— 那是 91porn 列表页模板自带的通用标题，
// 不是视频标题。不过滤的话会被当成「解析成功」，反而掩盖了空壳页。
// 91porn 把真页面内容用 HTML 注释包起来做软屏蔽时，页面状态码仍是 200，
// 不会触发 App 的验证流程。这里识别这种空壳页并 noteChallenge，
// 交回给真 WebView 去抓（WebView 的指纹和 UA 一致，实测能拿到 8 万字符真页面）。
// 站点 2026-12 把空壳页的通用标题换成了长句 "Free porn video, free amateur video,
// free xxx video"。这类标题一律归零，否则 detail 会误判成解析成功、把英文标题
// 显示出来（用户实测的截图就是它）。用前缀匹配，站点再换词也能兜住。
const GENERIC_TITLES = ['free video', 'free  video', 'free videos'];
function isGenericTitle(title) {
  const s = String(title || '').replace(/\s+/g, ' ').trim().toLowerCase();
  if (GENERIC_TITLES.indexOf(s) >= 0) return true;
  // "free ... video" 连续堆砌（含逗号分隔的多段）＝站点模板 SEO 标题，不是真标题
  return /^free\b[\s\S]*\bvideo\b/i.test(s) && (s.match(/\bvideo\b/g) || []).length >= 1 &&
    s.indexOf('porn') >= 0 && s.length <= 120;
}

// 页面是不是「被站点软屏蔽的空壳」。
// 实测 91porn 对「UA 声称是 Safari、TLS 指纹却是别的客户端」的请求会返回 200，
// 但正文只给页面头部，真正的视频内容被大量 HTML 注释包住：
//   长度只有一万出头（正常详情页 4 万+）、没有播放器（无 source / vbG）、
//   却有一堆 <!-- 注释块。
// 关键：这种页面状态码是 200，不会触发 App 的「需要验证」流程，于是永远拿不到
// 真页面。识别出来后要主动 noteChallenge 登记，交给 App 用真 WebView 去抓——
// WebView 的指纹和 UA 是一致的，实测能拿到 8 万字符的真页面。
function isEmptyShell(html) {
  const text = String(html || '');
  if (text.length > 30000) return false;
  const comments = text.split('<!--').length - 1;
  const hasPlayer = text.indexOf('vbG') >= 0 || /<source[^>]+src=/.test(text);
  return !hasPlayer && comments >= 5;
}

// 站点分页导航在 <div class="pagingnav">...</div> 里，当前页是 <span class="pagingnav">N</span>，
// 其它页是 <a href="...page=N">N</a>，还有 &laquo;/&raquo; 的上一页/下一页链接。
//
// 绝不能用「本页条数 >= 20」猜有没有下一页：91 对冷门词/空结果会 fallback 成一屏
// 推荐视频，每页都有 20+ 条**不重复**的卡片，一路翻到 page=90 都还有内容，直到
// page=150 才 403。而站点自己的分页导航在最后一页就不带下一页链接了。
// 所以这里直接读导航：找到当前页，只要后面还有更大的页码或 &raquo;，才算有下一页。
// 取不到分页区块时保守返回 false（宁可少翻一页，也不要无限转圈）。
function hasNextPage(html, currentPage) {
  const text = String(html || '');
  const block = text.match(/class=["']pagingnav["'][\s\S]*?<\/div>/i);
  if (!block) return false;
  const seg = block[0];
  const cur = Math.max(1, Number(currentPage) || 1);
  // 下一页快捷链接 &raquo; / »
  if (/&raquo;|»/.test(seg)) return true;
  // 所有 page=N 链接里，只要有 N > 当前页，就算还有下一页
  const re = /page=(\d+)/g;
  let m;
  while ((m = re.exec(seg)) !== null) {
    if (Number(m[1]) > cur) return true;
  }
  return false;
}

// 登记该 URL，让 App 用验证过的 WebView 重抓并塞进页缓存。
function askWebView(pageUrl) {
  try {
    if (typeof host.noteChallenge === 'function') host.noteChallenge(pageUrl);
  } catch (e) { /* 老版本 App 没有这个接口时忽略 */ }
}

// 详情页地址：必须用带 c= 校验参数的完整链接（裸 viewkey 会被 Cloudflare 403 /
// 返回空壳）。依次尝试：① 列表页存下的该视频完整链接（进程内存，杀后台会丢）；
// ② 用持久化 state 里的会话令牌重建（杀后台后靠这条救命）；③ 实在没有令牌才
// 退回裸链接（游客态或首次进入，站点多半挑战，交给上层走验证流程）。
function detailUrl(key) {
  // 2026-12-31 实测定论：搜索结果卡片里的 c= 令牌在详情页会把页面打成
  // 200 空正文（同一 viewkey，WebView 抓裸链接拿到 45922 字符真页面，
  // 抓带 &c= 的链接直接失败）；首页/分类能播只是因为它们的 c= 恰好有效。
  // 因此统一以裸链接为首选——它同时是 prefetchUrl 返回的 URL，
  // WebView 预抓缓存和模块 host.fetch 才能严格命中同一条；带 c= 的链接
  // 退到 fetchDetailPage 的兜底顺序，不再让坏令牌挡住真页面。
  return SITE + '/view_video.php?viewkey=' + key;
}

// 取详情页 HTML：带 c= 的完整链接优先；拿到空壳/报错就退回裸链接再试一次。
// 返回真正取到内容的那条 URL，播放时的 Referer 要用同一个（站点校验一致性）。
function fetchDetailPage(key) {
  const bare = detailUrl(key);
  const urls = [bare];
  // 卡片里带 c= 的完整链接（首页/分类实测有效）作为兜底
  try {
    const cached = String(host.cacheGet('page:' + key) || '');
    if (cached && cached.indexOf('view_video.php') >= 0 && urls.indexOf(cached) < 0) urls.push(cached);
  } catch (e) { /* 忽略 */ }
  // 持久化 state 里最新会话令牌重建的标准链接
  const csrf = csrfOf();
  if (csrf) {
    const rebuilt = SITE + '/view_video.php?viewkey=' + key +
      '&page=1&c=' + encodeURIComponent(csrf) + '&viewtype=basic&category=md';
    if (urls.indexOf(rebuilt) < 0) urls.push(rebuilt);
  }
  let result = { html: '', url: bare };
  let best = { html: '', url: bare, score: 0 };
  let limited = null;
  for (let i = 0; i < urls.length; i++) {
    try {
      const html = get(urls[i]);
      if (!html) continue;
      if (isLoginLimited(html)) {
        if (!limited) limited = { html: html, url: urls[i] };
        continue;
      }
      // 只有带真实播放器或真标题的才算成功；空壳/模板页继续尝试下一条
      const score = (html.indexOf('vbG') >= 0 || decodeSources(html).length > 0) ? 3
        : (detailMeta(html).title ? 2 : (isEmptyShell(html) ? 0 : 1));
      if (score > best.score) {
        best = { html: html, url: urls[i], score: score };
        result = { html: html, url: urls[i] };
      }
      if (score >= 2) return result;
    } catch (e) { /* 换下一条 */ }
  }
  // 三条都拿到空壳：抓一次列表页刷新 c=，用新令牌重建再试一次（自愈，不弹验证）
  if (isEmptyShell(result.html)) {
    try {
      const listHtml = get('/v.php?next=watch');
      const fresh = saveCsrf(listHtml);
      if (fresh) {
        const rebuilt = SITE + '/view_video.php?viewkey=' + key +
          '&page=1&c=' + encodeURIComponent(fresh) + '&viewtype=basic&category=md';
        const html = get(rebuilt);
        if (html && !isEmptyShell(html)) result = { html: html, url: rebuilt };
      }
    } catch (e) { /* 刷新失败就维持原结果，交给上层报空壳 */ }
  }
  // 所有候选都拿不到真页面，但其中一条是登录墙：把登录墙交回上层，
  // 让 detail() 第一时间提示登录，而不是误报「页面空内容」。
  if ((!result.html || isEmptyShell(result.html)) && limited) return limited;
  return result;
}

function detailMeta(html) {
  const t = html.match(/<title[^>]*>([\s\S]*?)<\/title>/);
  let title = t ? clean(t[1]) : '';
  title = title.replace(/\s*-\s*91porn\s*$/i, '').trim();
  if (SITE_TITLES.indexOf(title.toLowerCase()) >= 0) title = '';
  // <title> 拿不到时依次兜底 og:title / <h1>：新视频页面有些是空 title，
  // 直接返回空会导致详情页没标题、也判断不出到底是不是限制页。
  if (!title) {
    const og = html.match(/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']*)["']/i) ||
      html.match(/<meta[^>]+content=["']([^"']*)["'][^>]+property=["']og:title["']/i);
    if (og) title = clean(og[1]).replace(/\s*-\s*91porn\s*$/i, '').trim();
  }
  if (!title) {
    const h1 = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
    if (h1) title = clean(h1[1]).trim();
  }
  // "Free video" / "Free porn video, free amateur video..." 是站点模板标题，等于没解析到。
  if (isGenericTitle(title)) title = '';
  // 站点改版后 <title> 只剩 "91porn"、h1 是模板的 "Free video"，两者都被过滤掉，
  // 真实标题改在别处。按可靠性依次尝试；全都拿不到就保持空——detail() 会删掉
  // title 字段，让 App 继续用列表页那个正确的标题，不会显示 viewkey。
  if (!title) {
    const candidates = [
      /<h4[^>]*>([\s\S]{2,300}?)<\/h4>/i,
      /class="[^"]*(?:video-title|viewvideo-title|video_title)[^"]*"[^>]*>([\s\S]{2,300}?)<\//i,
      /<meta[^>]+name=["']description["'][^>]+content=["']([^"']{2,300})["']/i,
      /<meta[^>]+content=["']([^"']{2,300})["'][^>]+name=["']description["']/i,
    ];
    for (let i = 0; i < candidates.length; i++) {
      const m = html.match(candidates[i]);
      if (!m) continue;
      let text = clean(m[1]).replace(/\s*[-|–]\s*91porn.*$/i, '').replace(/\s+/g, ' ').trim();
      if (text.length < 4 || text.length > 120) continue;
      const lower = text.toLowerCase();
      if (SITE_TITLES.indexOf(lower) >= 0 || isGenericTitle(text)) continue;
      title = text;
      break;
    }
  }
  const poster = html.match(/<video[^>]*poster="([^"]+)"/);
  const dur = html.match(/<span class="duration">([^<]+)<\/span>/);
  return { title: title, poster: poster ? poster[1] : '', duration: dur ? clean(dur[1]) : '' };
}

// cookie 里有哪些名字（只输出名字，不输出值，避免泄露登录凭据）。
// 用来判断「登录态到底有没有存下来」：正常登录后应该有 PHPSESSID 之类的会话 cookie。
function cookieNames() {
  const raw = cookieOf();
  if (!raw) return '(空)';
  const names = [];
  const parts = raw.split(';');
  for (let i = 0; i < parts.length; i++) {
    const name = String(parts[i]).split('=')[0].trim();
    if (name && names.indexOf(name) < 0) names.push(name);
  }
  return names.length ? names.join(',') : '(空)';
}

// 只在「解析失败 / 没播放地址」时输出，用来一次性看清页面到底是什么：
// 长度、title / og:title / h1 各自解析到什么、有没有限制语、有几条源、
// 从已登录的页面里解析欢迎用户名（如「欢迎，lj411303」），存进模块 state，
// 供 App「设置 → 站源账号」的 91 账号卡片显示。只在拿到真用户名时写，
// 且用户名变化才落盘，避免每次列表请求都触发一次 SaveState。
function rememberAccountName(html) {
  const text = clean(html || '').replace(/\s+/g, ' ');
  const m = text.match(/(?:欢迎|歡迎)[，,：:\s]*([^\s，,：:]{1,24})/) ||
            text.match(/(?:welcome|hi)[，,：:\s]+([^\s，,：:]{1,24})/i);
  if (!m) return;
  const name = m[1].trim();
  // 排除「欢迎来到 91porn」「欢迎回来」这类不是用户名的词。
  if (!name || /^(来到|光临|回来|back|guest|游客|you|to|the)/i.test(name)) return;
  if (/porn|91|视频/i.test(name) && name.length > 12) return;
  try {
    const old = String(host.loadState('accountName') || '');
    if (old !== name) host.saveState('accountName', name);
  } catch (e) { /* state 不可用时静默 */ }
}

// 有没有 vbG 令牌（/vlk.php 换地址要用），以及正文前 120 字。
// 不带完整 HTML，避免日志被刷爆，也不会泄露 cookie。
function describePage(html) {
  const text = String(html || '');
  const pick = (re) => {
    const m = text.match(re);
    return m ? clean(m[1]).replace(/\s+/g, ' ').slice(0, 48) : '';
  };
  const plain = clean(text).replace(/\s+/g, ' ').slice(0, 120);
  // 登录态判断：未登录的页面会同时出现「登录」链接，已登录只有「退出」。
  // 单看「退出」不可靠——页面模板可能静态就带着它，所以要求两者互斥才算已登录。
  const body = clean(text).replace(/\s+/g, ' ');
  const welcomeName = (body.match(/欢迎[,，:：]?\s*([^\s<]{0,20})/) || [])[1] || '';
  const hasLogout = /退出|登出|logout|log\s*out|sign\s*out/i.test(text);
  const hasLoginLink = /href="[^"]*login\.php[^"]*"[^>]*>\s*(?:登录|登錄|login)/i.test(text) ||
    /(?:href="[^"]*login\.php[^"]*"[^>]*>\s*了?\s*登录)/i.test(text);
  const cleanWelcome = welcomeName.replace(/^[-–—>=\s]+/, '').trim();
  const realUser = cleanWelcome !== '' && !/^(游客|遊客|guest|登录|登錄|注册|註冊)/i.test(cleanWelcome);
  const loggedIn = realUser || (hasLogout && !hasLoginLink);
  return 'len=' + text.length +
    ' title=' + JSON.stringify(pick(/<title[^>]*>([\s\S]*?)<\/title>/)) +
    ' og=' + JSON.stringify(pick(/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']*)["']/i)) +
    ' h1=' + JSON.stringify(pick(/<h1[^>]*>([\s\S]*?)<\/h1>/)) +
    ' 限制语=' + (isLoginLimited(text) ? '是' : '否') +
    ' 源数=' + decodeSources(text).length +
    ' vbG=' + (text.indexOf('vbG') >= 0 ? '有' : '无') +
    ' 登录态=' + (loggedIn ? '已登录' : '未登录') +
    ' 欢迎名=' + JSON.stringify(cleanWelcome.slice(0, 16)) +
    ' 退出链接=' + (hasLogout ? '有' : '无') +
    ' 登录链接=' + (hasLoginLink ? '有' : '无') +
    ' cookie名=' + cookieNames() +
    ' 注释块=' + (text.split('<!--').length - 1) +
    ' 正文=' + JSON.stringify(plain);
}

// 详情页里可能有多条源：明文 <source>、被注释包住的备用源、以及 strencode2 编码的那条。
function decodeSources(html) {
  const urls = [];
  function push(u) {
    if (u && u.indexOf('http') === 0 && urls.indexOf(u) < 0) urls.push(u);
  }
  const reEnc = /strencode2\(\s*"([^"]+)"\s*\)/g;
  let m;
  while ((m = reEnc.exec(html)) !== null) {
    let t = m[1];
    try { t = decodeURIComponent(t); } catch (e) { /* 保持原样 */ }
    const s = t.match(/src\s*=\s*['"]([^'"]+)['"]/);
    if (s) push(s[1]);
  }
  const reSrc = /<source[^>]+src="([^"]+\.(?:mp4|m3u8)[^"]*)"/g;
  while ((m = reSrc.exec(html)) !== null) push(m[1]);
  return urls;
}

// ── 发布者（作者 / 上传者）────────────────────────────────────
// 只加抓取，原有解析逻辑一行不动。
// 取法从强到弱依次尝试，命中即返回：
//   ⓪ 带作者类名的容器（class="user-info" / "author" / "uploader" / "publisher" …）里的作者链接
//      —— pornhub 上验证最有效的一层，91 的页面同样有这类容器
//   ①「作者 / 上传者 / Uploaded by」标签之后紧跟的作者链接
//   ② 标签之后只有纯文本名字（没有 UID，只能显示、不能跳转）
//   ③ 信息区里作者链接去重后只剩一个 UID
//   ④ 信息区里同一作者出现 2 次以上（投票）
//   ⑤ <meta name="author"> / JSON-LD 的 author.name
// 全部落空返回 null：宁可没有作者，也不能把侧栏推荐位当成作者。
// 另外加了一道保护：连续 3 个不同视频解析出同一个人 → 判定为推荐位，直接丢弃。

// 信息区：标题附近开始，遇到「相关推荐 / 评论」就结束。
// 详情页的推荐位、侧栏、猜你喜欢都在这个范围之外。
function authorScan(html) {
  if (!html) return '';
  html = String(html)
    .replace(/<style[\s\S]*?<\/style>/gi, ' ')
    .replace(/<script[\s\S]*?<\/script>/gi, ' ');
  // 91 的信息表容器有稳定标识（id=videodetails / videodetails-yakov）。
  // 不能优先按 video-title 定位：页面后段的推荐位卡片也带这个类名，
  // 一 search 就落到 48 万字符之后，42 万处的作者区块会被整块切掉。
  const box = String(html).search(/id=["']?videodetails|videodetails-yakov|id=["']?video-details|视频信息/i);
  let start = 0;
  if (box > 0) {
    start = box;
  } else {
    const t = html.search(/<h1[\s>]|id="viewvideo-title"|class="[^"]*(?:video-title|videoTitle)[^"]*"/i);
    if (t > 0) start = Math.max(0, t - 1200);
  }
  let win = String(html).slice(start, start + 9000);
  const cut = win.search(/相关视频|相關視頻|猜你喜欢|猜你喜歡|推荐视频|推薦視頻|相關推薦|相关推荐|related-videos|id="related"|class="[^"]{0,40}related[^"]{0,40}"|热门视频|熱門視頻|评论区|評論區|留言列表|全部留言|class="[^"]{0,40}comments?[^"]{0,40}"|id="comments?"/i);
  if (cut > 0) win = win.slice(0, cut);
  return win;
}

const AUTHOR_LABEL_RE = /(?:作者|上传者|投稿人|發布者|发布者|原作者|UP主|Uploaded\s*by|Added\s*by|Owner|Uploader)/gi;
const AUTHOR_HREF_PART = '(?:(?:uvideos|uprofile|user_followed|compose)\\.php\\?[^"]*(?:UID|receiver)=[A-Za-z0-9_-]+|[?&](?:UID|receiver)=[A-Za-z0-9_-]+)';
const AUTHOR_A_RE = new RegExp('<a[^>]+href="([^"]*' + AUTHOR_HREF_PART + '[^"]*)"[^>]*>([\\s\\S]{0,120}?)<\\/a>', 'i');

function authorAbsUrl(href) {
  const h = String(href == null ? '' : href).replace(/&amp;/g, '&').trim();
  if (!h) return '';
  if (h.indexOf('//') === 0) return 'https:' + h;
  if (h.indexOf('http') === 0) return h;
  return SITE + (h.charAt(0) === '/' ? h : '/' + h);
}

// 91 的 UID 早就不是纯数字了：现在是 43 位 base64url 串
// （例：kBBKslfHMfbdEHWuSL6NpZLJbRcwu4vhjWHzR3aH5Seu6w）。
// 只认 \d 会让页面上每一条作者链接都解析失败，这是「几乎看不到作者」的根因。
function authorUidOf(href) {
  const m = String(href || '').replace(/&amp;/g, '&').match(/[?&](?:UID|uid|receiver)=([A-Za-z0-9_\-]{6,80})/);
  return m ? m[1] : '';
}

// 真实页面写的是「作者: jiuyaoni ( 发送消息 ) 点此关注」，
// 直接取标签后面的文本会把括号、按钮字一起带进来，再被长度闸门挡掉。
function authorNameClean(raw) {
  let n = String(raw == null ? '' : raw).replace(/&nbsp;/g, ' ').replace(/\s+/g, ' ').trim();
  n = n.replace(/^(?:作者|上传者|投稿人|發布者|发布者|原作者|UP主|Uploaded\s*by|Added\s*by|Owner|Uploader)\s*[：:]?\s*/i, '').trim();
  n = n.split(/[（(\[【|｜]/)[0].trim();
  n = n.replace(/(发送消息|發送消息|发消息|点此关注|點此關注|关注|私信|举报|舉報|收起|展开|複製|复制).*$/, '').trim();
  n = n.replace(/[：:，,。;；、\-–—]+$/, '').trim();
  return n;
}

// 名字闸门：页面导航、按钮、栏目名都会被当成「作者名」，
// 典型的就是把「视频」「首页」这种词显示成创作者。这里统一挡掉。
const AUTHOR_NAME_BAD = /^(视频|視頻|首页|首頁|分类|分類|标签|標籤|更多|热门|熱門|最新|推荐|推薦|收藏|评论|評論|播放|登录|登錄|注册|註冊|原创|原創|全部|返回|主页|主頁|用户|用戶|会员|會員|设置|設置|搜索|分享|下载|下載|举报|舉報|关注|關注|私信|详情|詳情|查看|观看|觀看|更多视频|查看全部|免费|免費|高清|无码|無碼)$/;

function authorNameOk(name) {
  const n = String(name == null ? '' : name).replace(/\s+/g, ' ').trim();
  if (!n) return false;
  if (n.length < 2 || n.length > 32) return false;
  if (AUTHOR_NAME_BAD.test(n)) return false;
  if (/^(视频|視頻|首页|首頁|分类|分類|标签|標籤)/.test(n)) return false;
  if (/[\/\\]|https?:|www\./.test(n)) return false;
  // 页面把样式内联在 <style> 里，随机 class 让正则可能抓到 CSS 片段
  if (/[{}<>]|::|attr\s*\(|content\s*:|!important|@media|var\(--/i.test(n)) return false;
  if (/^(?:content|attr|before|after|important|display|none)$/i.test(n)) return false;
  // 纯符号（***、···、---）不是名字：站点把隐藏作者显示成 ***，交由 UID 兜底
  if (/^[*·•\-\s]+$/.test(n)) return false;
  // 日期/时间不是作者名（2026-11-22、2026/11/22、2026年11月22日）
  if (/^\d{4}[-/年.]\d{1,2}[-/月.]\d{1,2}/.test(n)) return false;
  // HTML/JS 残留：引号、脚本关键字、属性名（-b2452) attr / iI6yev7g" / vascript:void）
  if (/["']|\battr\b|javascript|void|\bstyle\s*=|\bclass\s*=/.test(n)) return false;
  return true;
}

// 导航/功能链接不是作者主页
const AUTHOR_HREF_BAD = /(?:\/v\.php|\/view_video|\/index\.php|\/search_result|\/login|\/logout|\/register|\/faq|\/contact|\/dmca|\/advertise|\/upload|\/tags?\b|\/category|\/comment)/i;

// 所有作者链接（保留重复，重复次数就是投票数）
function authorLinkList(html) {
  const out = [];
  if (!html) return out;
  const re = new RegExp('<a[^>]+href="([^"]*' + AUTHOR_HREF_PART + '[^"]*)"[^>]*>([\\s\\S]{0,120}?)<\\/a>', 'gi');
  let m;
  while ((m = re.exec(html)) !== null) {
    const id = authorUidOf(m[1]);
    if (!id) continue;
    out.push({
      author: clean(m[2]).replace(/\s+/g, ' ').trim(),
      authorId: id,
      authorUrl: authorAbsUrl(m[1])
    });
  }
  return out;
}

// ⓪ 作者类名容器：先定位类名，再在容器内挑第一个「名字合法、不是导航链接」的链接。
// 容器里的第一个链接常常是头像/分类入口（文本就是「视频」），所以不能直接取第一个。
function labeledAuthor(region) {
  if (!region) return null;
  const boxRe = /class="((?:[^"]*\s)?(?:author|uploader|creator|publisher|user-info|user-name|username|up-info|video-user)[^"]*)"/i;
  const bm = region.match(boxRe);
  if (!bm) return null;
  const cls = bm[1].toLowerCase();
  if (/nav|menu|header|footer|sidebar|aside|tab|pager|toolbar|breadcrumb/.test(cls)) return null;
  const head = region.slice(bm.index, bm.index + 240);
  if (/logout|signin|sign_in|\/login|register|signup/i.test(head)) return null;
  let tail = region.slice(bm.index + bm[0].length, bm.index + bm[0].length + 600);
  const close = tail.search(/<\/div>/i);
  if (close > 0) tail = tail.slice(0, close);
  const re = /<a[^>]+href="([^"]+)"[^>]*>([\s\S]{0,120}?)<\/a>/gi;
  let m;
  while ((m = re.exec(tail)) !== null) {
    if (AUTHOR_HREF_BAD.test(m[1])) continue;
    if (/(logout|login|register|signup|member\.php)/i.test(m[1])) continue;
    const name = clean(m[2]).replace(/\s+/g, ' ').trim();
    if (!authorNameOk(name)) continue;
    return { author: name, authorId: authorUidOf(m[1]), authorUrl: authorAbsUrl(m[1]) };
  }
  return null;
}

// 投票：返回票数最多的候选
function voteAuthor(list) {
  const buckets = {};
  for (const a of list) {
    const key = String(a.authorId || a.author).toLowerCase();
    if (!key) continue;
    if (!buckets[key]) buckets[key] = { info: a, n: 0 };
    buckets[key].n += 1;
  }
  let best = null, total = 0;
  for (const key in buckets) {
    total += buckets[key].n;
    if (!best || buckets[key].n > best.n) best = buckets[key];
  }
  return { best: best, total: total };
}

// 连续 3 个不同视频投给同一个人 → 这就是站方固定的推荐位，丢弃。
function authorLooksBroken(key, info) {
  if (!info || !key) return false;
  const sig = String(info.authorId || info.author).toLowerCase();
  let hist = [];
  try { hist = JSON.parse(String(host.loadState('author-hist') || '[]')); } catch (e) { hist = []; }
  if (!hist || typeof hist.length !== 'number') hist = [];
  const distinct = {};
  for (const h of hist) if (h && h.a === sig && h.k) distinct[h.k] = 1;
  if (!distinct[key] && Object.keys(distinct).length >= 3) {
    try { host.log('91作者疑似固定推荐位，已丢弃: ' + sig); } catch (e) { /* 忽略 */ }
    return true;
  }
  hist.unshift({ k: key, a: sig });
  if (hist.length > 12) hist = hist.slice(0, 12);
  try { host.saveState('author-hist', JSON.stringify(hist)); } catch (e) { /* 忽略 */ }
  return false;
}


// 页面可能把中文写成 &#20316;&#32773; 这样的实体，"作者"两个字就匹配不到。
// 只解数字实体和 &nbsp;，不动 &lt; &gt;，否则会把 HTML 结构改坏。
function decodeEntities(raw) {
  return String(raw == null ? '' : raw)
    .replace(/&#x([0-9a-fA-F]+);/g, function (_, h) { return String.fromCharCode(parseInt(h, 16)); })
    .replace(/&#(\d+);/g, function (_, d) { return String.fromCharCode(parseInt(d, 10)); })
    .replace(/&nbsp;/gi, ' ');
}

// 「发送消息」按钮的 compose.php?receiver=UID 只属于本视频作者：
// 推荐位卡片、评论区都不会有它。比"作者"这两个字可靠得多，也不怕模板改版。
function composeAuthor(html) {
  const s = String(html || '');
  const re = /compose\.php\?[^"']*receiver=([A-Za-z0-9_\-]{6,80})/gi;
  let m, uid = '', at = -1;
  while ((m = re.exec(s)) !== null) {
    if (!uid) { uid = m[1]; at = m.index; }
    else if (m[1] !== uid) return null; // 出现多个不同的人，宁可不认
  }
  if (!uid || at < 0) return null;

  // ① 同一 UID 的作者主页链接，文本就是作者名
  const near = s.slice(Math.max(0, at - 900), at + 900);
  const same = authorLinkList(near).filter(function (l) { return l.authorId === uid; });
  for (const l of same) {
    const name = authorNameClean(l.author);
    if (authorNameOk(name)) return { author: name, authorId: uid, authorUrl: l.authorUrl };
  }
  // ② 名字不是链接：取「发送消息」前面最后一段完整标签文本。
  //    注意不能整体去标签——compose 前面往往停在 href="/ 这种半截标签上。
  const before = s.slice(Math.max(0, at - 600), at);
  const chunks = before.split('>');
  for (let i = chunks.length - 1; i >= 0; i--) {
    const raw = chunks[i].split('<')[0].replace(/&nbsp;/g, ' ').trim();
    const name = authorNameClean(raw);
    if (authorNameOk(name)) {
      return { author: name, authorId: uid, authorUrl: SITE + '/uvideos.php?UID=' + uid };
    }
  }
  // 名字被字体加密（data-* + 自定义字体），服务端拿不到明文：用「用户+UID前6位」
  // 占位，保住「点作者看作品」的能力。
  return { author: authorDisplayName('', uid), authorId: uid, authorUrl: SITE + '/uprofile.php?UID=' + uid };
}

// 极短诊断，塞进简介里让人一眼看到（App 的模块日志要靠新版才显示）
function authorDiagShort(html) {
  const win = authorScan(html) || '';
  const labels = String(win).match(AUTHOR_LABEL_RE) || [];
  const links = authorLinkList(win);
  const mail = (String(html || '').match(/compose\.php\?[^"']*receiver=/gi) || []).length;
  return '标' + labels.length + '/链' + links.length + '/信' + mail;
}

function authorDisplayName(name, uid) {
  const text = String(name == null ? '' : name).trim();
  if (text && !/^[*\u00b7\u2022\s]+$/.test(text)) return text;
  return uid ? '用户' + String(uid).slice(0, 6) : '';
}

// 站点把作者名拆成 data-a / data-b 两段，用 CSS attr() 拼接显示，
// 元素里没有文本节点，只能读属性再拼。
function splitAuthorName(html) {
  const box = /class="title\s+vun"[^>]*>/.exec(html);
  if (!box) return null;
  const a = /data-a="([^"]*)"/.exec(box[0]);
  const b = /data-b="([^"]*)"/.exec(box[0]);
  if (!a && !b) return null;
  const name = decodeEntities((a ? a[1] : '') + (b ? b[1] : '')).trim();
  const before = html.slice(Math.max(0, box.index - 300), box.index);
  const href = /uprofile\.php\?UID=([A-Za-z0-9_-]+)/.exec(before) ||
    /uvideos\.php\?UID=([A-Za-z0-9_-]+)/.exec(before);
  return { name: name, uid: href ? href[1] : '' };
}

// 站点把文本拆进随机命名属性的空元素里，例如：
//   <span class="u064def" data-684fe="" data-64cdb="登" data-3c25e="录"></span>
// 显示时由 CSS 的 attr() 拼成「登录」，但在 HTML 文本里一个字都读不到。
// 这里按属性出现顺序把非空值拼回去，让后续的作者名解析能拿到真实文本。
// 只处理 class 形如 u+十六进制的空 span，不会碰正常元素。
function unmaskSplitText(html) {
  return String(html || '').replace(/<span\b[^>]*class="u[0-9a-f]{4,}"[^>]*>\s*<\/span>/gi, function (tag) {
    const vals = [];
    const re = /data-[0-9a-z]+="([^"]*)"/gi;
    let m;
    while ((m = re.exec(tag)) !== null) {
      const value = m[1];
      if (value && value.replace(/\s/g, '') !== '') vals.push(value);
    }
    return vals.join('');
  });
}

function authorOf(html, key) {
  // 站点把部分文本拆进随机命名的 data-* 属性（class="u064def" data-64cdb="登"
  // data-3c25e="录"），元素本身没有文本节点，靠 CSS attr() 拼出来显示。
  // 先把这些片段按属性出现顺序拼回纯文本，原有解析逻辑就能正常读到名字。
  html = unmaskSplitText(decodeEntities(html));
  const split = splitAuthorName(html);
  if (split && authorNameOk(split.name)) {
    return {
      author: split.name,
      authorId: split.uid,
      authorUrl: split.uid ? SITE + '/uprofile.php?UID=' + split.uid : '',
    };
  }
  const win = authorScan(html);
  if (!win) return null;
  let m;

  // ⓪ 作者类名容器（最贴近本视频，pornhub 上最有效的一层）
  const labeled = labeledAuthor(win);
  if (labeled) return labeled;

  // ⓪b 私信锚点：本视频专属，优先级高于一切文字标签
  const mailed = composeAuthor(html);
  if (mailed && !authorLooksBroken(key, mailed)) return mailed;

  // ① 标签锚定：标签本身是强证据，后面紧跟作者链接时出现一次就认。
  AUTHOR_LABEL_RE.lastIndex = 0;
  let lb;
  while ((lb = AUTHOR_LABEL_RE.exec(win)) !== null) {
    // 标签必须独立成词：「投票作者」「原作者声明」里夹着的「作者」不算标签
    const prev = lb.index > 0 ? win.charAt(lb.index - 1) : '';
    if (/[\u4e00-\u9fa5A-Za-z]/.test(prev)) continue;
    const seg = win.slice(lb.index, lb.index + 320);
    const a = seg.match(AUTHOR_A_RE);
    if (a) {
      const between = seg.slice(lb[0].length, seg.indexOf(a[0]));
      if (!/(作者|上传者|投稿人|UP主|Uploaded\s*by|Owner|Uploader)/i.test(between)) {
        const id = authorUidOf(a[1]);
        const name = authorNameClean(clean(a[2]));
        if (id && authorNameOk(name)) return { author: name, authorId: id, authorUrl: authorAbsUrl(a[1]) };
      }
    }
    // ② 标签后面是纯文本：只认「标签: 名字」，排除统计类文字。
    m = seg.match(/^(?:[\s\S]{0,20}?)[：:]\s*([^<\n\r]{1,60})/);
    if (m) {
      const name = authorNameClean(clean(m[1]));
      if (authorNameOk(name) && !/^[\d\s:：.\/]+$/.test(name) &&
          !/(次|播放|收藏|评论|时间|上传于|浏览)/.test(name)) {
        // 名字旁边一般就是作者主页 / 私信链接（compose.php?receiver=），
        // 能取到 UID 就一起带上；取不到才留空，交由 App 按名字搜索兜底。
        const nearAll = authorLinkList(seg);
        const near = nearAll.filter(function (l) {
          return l.author && (l.author.indexOf(name) >= 0 || name.indexOf(l.author) >= 0);
        })[0] || nearAll[0];
        return {
          author: name,
          authorId: near ? near.authorId : '',
          authorUrl: near ? near.authorUrl : '',
        };
      }
    }
  }

  // ③ 信息区里只出现过一个作者 UID
  const links = authorLinkList(win);
  const ids = {};
  for (const l of links) ids[l.authorId] = 1;
  const uniq = Object.keys(ids);
  if (uniq.length === 1) {
    const first = links[0];
    const name = authorNameOk(first.author) ? first.author : '';
    return {
      author: authorDisplayName(name, first.authorId),
      authorId: first.authorId,
      authorUrl: first.authorUrl,
    };
  }

  // ④ 信息区投票：同一个作者出现 2 次以上才算
  const voted = voteAuthor(links);
  if (voted.best && voted.best.n >= 2 && authorNameOk(voted.best.info.author)) {
    if (authorLooksBroken(key, voted.best.info)) return null;
    return voted.best.info;
  }

  // ⑤ 页面脚本里内联的用户信息（"uid":123 … "username":"xxx"），比 DOM 文本可靠
  let uid = '', uname = '';
  let mm = html.match(/"(?:uid|user_id|userId|userid)"\s*:\s*"?([A-Za-z0-9_\-]{1,80})"?[\s\S]{0,300}?"(?:username|user_name|nickname|uname)"\s*:\s*"([^"]{1,40})"/i);
  if (mm) { uid = mm[1]; uname = mm[2]; }
  if (!uname) {
    mm = html.match(/"(?:username|user_name|nickname|uname)"\s*:\s*"([^"]{1,40})"[\s\S]{0,300}?"(?:uid|user_id|userId|userid)"\s*:\s*"?([A-Za-z0-9_\-]{1,80})"?/i);
    if (mm) { uname = mm[1]; uid = mm[2]; }
  }
  if (uname) {
    const nm = clean(uname).replace(/\s+/g, ' ').trim();
    if (authorNameOk(nm)) {
      return { author: nm, authorId: uid || '', authorUrl: uid ? SITE + '/uvideos.php?UID=' + uid : '' };
    }
  }

  // ⑥ 结构化数据（先信息区、再整页）
  for (const src of [win, html]) {
    const meta = String(src || '').match(/<meta[^>]+name=["']author["'][^>]+content=["']([^"']+)["']/i);
    if (meta) {
      const name = clean(meta[1]).replace(/\s+/g, ' ').trim();
      if (name) return { author: name, authorId: '', authorUrl: '' };
    }
    const lds = String(src || '').match(/"author"\s*:\s*\{[^{}]{0,200}?"name"\s*:\s*"([^"]+)"/gi) || [];
    if (lds.length === 1) {
      const nm = lds[0].match(/"name"\s*:\s*"([^"]+)"/i);
      if (nm) {
        const name = clean(nm[1]).replace(/\s+/g, ' ').trim();
        if (name) return { author: name, authorId: '', authorUrl: '' };
      }
    }
  }

  // ⑦ 全页的作者类名容器（信息区截取不准时的补救）
  return labeledAuthor(html);
}

// 取不到作者时打一条诊断：标签几处、作者链接几条、UID 几个、href 形态。
// 有这条日志就能判断是「页面没有作者」还是「规则没覆盖到这种模板」。
function authorDiag(html) {
  const win = authorScan(html);
  const labels = String(win || '').match(AUTHOR_LABEL_RE) || [];
  const links = authorLinkList(String(win || ''));
  const ids = {};
  for (const l of links) ids[l.authorId] = 1;
  const hrefs = String(html || '').match(/href="[^"]*UID=[^"]*"/gi) || [];
  const shapes = [];
  for (const h of hrefs) {
    const m = h.match(/uid=[A-Za-z0-9_\-]+/i);
    if (m && shapes.indexOf(m[0].replace(/\d+/g, '*')) < 0) shapes.push(m[0].replace(/\d+/g, '*'));
  }
  const boxes = [];
  const bre = /class="([^"]*(?:author|upload|creator|user|member|up-info)[^"]*)"/gi;
  let bm;
  while ((bm = bre.exec(String(html || ''))) !== null) {
    const c = bm[1].trim();
    if (c && c.length < 50 && boxes.indexOf(c) < 0) boxes.push(c);
    if (boxes.length >= 4) break;
  }
  const cands = links.slice(0, 3).map(function (l) { return (l.author || '?') + '@' + (l.authorId || '-'); }).join(',');
  return '信息区' + win.length + '字符/标签' + labels.length + '处/作者链接' + links.length +
    '条/UID' + Object.keys(ids).length + '个/候选[' + cands + ']/容器名[' + boxes.join('|') +
    ']/全页href形态[' + shapes.slice(0, 2).join(' ') + ']';
}

// 作者页的卡片结构可能和列表页不同。这里做宽松兜底：按 <a ...viewkey=KEY...> 切块取标题，
// 只在标准解析出 0 条时启用。
function parseLooseCards(html) {
  const out = [];
  const seen = {};
  const re = /<a[^>]+href="([^"]*viewkey=([0-9a-f]{12,32})[^"]*)"[^>]*>([\s\S]{0,600}?)<\/a>/gi;
  let m;
  while ((m = re.exec(html)) !== null) {
    const key = m[2];
    if (seen[key]) continue;
    const inner = m[3];
    let title = '';
    const t = inner.match(/title="([^"]{2,120})"/);
    if (t) title = clean(t[1]);
    if (!title) {
      const span = inner.match(/class="[^"]*title[^"]*"[^>]*>([\s\S]{0,120}?)</);
      if (span) title = clean(span[1]);
    }
    title = title.replace(/\s+/g, ' ').trim();
    if (!title) continue;
    const img = inner.match(/<img[^>]+(?:src|data-src)="([^"]+)"/);
    const dur = inner.match(/class="duration"[^>]*>([^<]+)</);
    seen[key] = 1;
    out.push({ sourceId: key, title: title, cover: img ? img[1] : '', duration: dur ? clean(dur[1]) : '' });
  }
  return out;
}

function toDrama(item) {
  const title = item.title || item.sourceId;
  const drama = {
    id: host.dramaId(item.sourceId),
    source: host.source,
    sourceId: item.sourceId,
    title: title,
    name: title,
    durationText: item.durationText || item.duration || '',
    desc: '',
    intro: '',
    cover: item.cover || '',
    totalEpisode: 1
  };
  if (item.badge) drama.badge = item.badge;
  if (item.tags && item.tags.length) drama.tags = item.tags;
  return drama;
}

module.exports = {
  validCategory(category) {
    return !category || CATEGORIES.some(function (entry) { return entry.id === category; });
  },

  // 预抓取：返回模块接下来要请求的完整 URL，App 用已验证的 WebView 抓进页缓存，
  // 模块的 host.fetch 就命中缓存、不再走会被 Cloudflare 拦的 Go 客户端。
  // 这是 iDuanJu「全程用验证过的 WebView 取页」在同步 FFI 架构下的等价实现：
  // 不依赖「失败后再补抓」的时序赛跑，而是取页前就备好真页面。
  //
  // 两种形态（Go/Dart 侧用第 5 个 kind 参数显式区分）：
  //   prefetchUrl(dramaId)                       → 详情页 URL（带会话 c= 令牌）
  //   prefetchUrl('', category, query, page, 'list') → 列表/搜索页 URL
  // 列表/搜索页不需要 c= 令牌，URL 必须和 catalogPage()/search() 里 get() 的
  // 字符串**逐字节一致**，否则 WebPage 缓存键对不上、预抓白做。
  prefetchUrl(sourceId, category, query, page, kind) {
    // kind='list' 显式标志列表/搜索预抓（首页 category 为空，不能靠它判断）。
    if (kind === 'list') {
      const kw = clean(query || '');
      const cat = clean(category || '');
      const n = Math.max(1, Number(page) || 1);
      if (kw) {
        return SITE + '/search_result.php?search_id=' + encodeURIComponent(kw) +
          '&search_type=search_videos&page=' + n;
      }
      return SITE + listPath(cat, n);
    }
    const id = String(sourceId || '').match(/[0-9a-f]{12,32}/);
    if (!id) return '';
    return detailUrl(id[0]);
  },

  categories() {
    return CATEGORIES;
  },

  catalogPage(page, category) {
    if (!this.validCategory(category)) throw new Error('没有分类 ' + category);
    const html = get(listPath(category, page));
    try { rememberAccountName(html); } catch (e) { /* 不影响列表 */ }
    const items = parseCards(html).map(toDrama);
    return { items: items, hasMore: hasNextPage(html, page) };
  },

  search(page, query) {
    const kw = clean(query || '');
    if (!kw) return { items: [], hasMore: false };
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);

    // 站点搜索分页直接用 URL 编码的关键词做 search_id：
    //   /search_result.php?search_id=<关键词>&search_type=search_videos&page=N
    //
    // 「一直转圈翻不到头」的真正根因（2026-12-10 实测确认）：
    //   91 对冷门词 / 空结果不会老老实实返回空，而是 fallback 成一屏**推荐视频**
    //   ——每页 20+ 条、且各页不重复（实测乱词 zzzzqqq 一路翻到 page=90 都有 23 条，
    //   page=150 才 403）。用「本页条数 >= 20」判断 hasMore 就会永远为真，一路翻到上限。
    //   而站点自己的分页导航在最后一页就不带下一页链接了（乱词 page=5 时 raquo 消失），
    //   所以改用 hasNextPage() 读分页导航判断，才是真正翻到头就停。
    //
    // 另一个坑：绝不能返回 warning。App 的 drama_feed 里
    //   _hasMore = page.hasMore || (page.warning 非空)
    // 只要有 warning 就会把「停止」变成「无限重试同一页」。限流/挑战页一律静默收尾。
    const url = '/search_result.php?search_id=' + encodeURIComponent(kw) +
      '&search_type=search_videos&page=' + n;
    let html = '';
    try {
      html = get(url);
    } catch (error) {
      // 深页 403/429、超时等一律静默收尾（无 warning），保留前面已加载的结果。
      return { items: [], hasMore: false };
    }
    // 挑战页（正文被注释、无卡片）也当"翻到头/被限流"处理，正常收尾。
    // 空正文时登记 WebView 补抓：App 侧 search() 会据此静默重抓并重试一次，
    // 不再把站点瞬时抖动误报成「没有找到，换个关键词试试」。
    if (!html || isEmptyShell(html)) {
      askWebView(url);
      return { items: [], hasMore: false };
    }
    const items = parseCards(html).map(toDrama);
    return { items: items, hasMore: hasNextPage(html, n) };
  },

  detail(sourceId) {
    const id = String(sourceId || '').match(/[0-9a-f]{12,32}/);
    if (!id) throw new Error('缺少 viewkey');
    const key = id[0];
    // 用列表页里带 c= 参数的完整链接（裸 viewkey 会被 Cloudflare 403）。
    const loaded = fetchDetailPage(key);
    const html = loaded.html;
    const pageUrl = loaded.url;
    const meta = detailMeta(html);
    // 登录墙必须在所有解析之前独立判断（2026-12-14 实测新增）：
    // 站点对游客的最新视频返回 4 万字符的「仅限登录用户观看，游客可以观看 10 天前」
    // 页面——它既不是空壳（>3万字符、注释不够多），模板 title 又可能非空，
    // 原来只在 isEmptyShell / !meta.title 分支里查 requireLogin 会整个漏掉，
    // 结果页面拿不到播放器地址、静默变成「首页这批永远播不了」，也不提示登录。
    // 这里第一时间识别，直接抛带「登录」字样的明确错误，让用户去验证登录。
    if (isLoginLimited(html)) {
      requireLogin(html, 'detail 登录墙');
    }
    // 空壳页优先判断，且放在标题判断之前：空壳页的模板标题（Free porn video...）
    // 可能让 meta.title 非空，若等 !meta.title 分支才处理就会漏掉、把英文标题
    // 显示给用户（实测截图）。真页面一定有播放器，不会被误判。
    if (isEmptyShell(html)) {
      requireLogin(html, 'detail 空壳页');
      askWebView(pageUrl);
      try {
        host.log('91porn 详情页被站点屏蔽（内容在注释里），已登记交给 WebView 重抓：' + key);
      } catch (e) { /* 忽略 */ }
      throw new Error('91porn 页面被站点屏蔽（内容被注释），已请应用用浏览器重新抓取，请稍等后点重试');
    }
    // 只有真的解析不出标题时，才可能是登录限制页。正常页面一律放行。
    if (!meta.title) {
      requireLogin(html, 'detail 解析不到标题');
      if (!html || html.length === 0) askWebView(pageUrl);
      try {
        host.log('91porn 详情页解析不到标题，页面诊断：' + describePage(html));
      } catch (e) { /* 忽略 */ }
    }
    try {
      // 每次都打，不用等出错：title + 有没有 cookie + cookie 名字（不含值）。
      // 如果这里看不到 PHPSESSID 之类的会话 cookie，说明登录态根本没存下来，
      // 站点就会按游客处理（作者名不显示、新视频不给播）。
      host.log('91porn detail 完成，title=' + String(meta.title || '').slice(0, 16) +
        '，带 cookie：' + (cookieOf() ? '是' : '否') + '（' + cookieNames() + '）');
    } catch (e) { /* 忽略 */ }

    // 播放地址必须走 /vlk.php。
    // 页面 HTML 里的 strencode2 地址是 fallback（fake()），实测大量视频在 CDN 上残缺：
    // 文件尾部 Range 直接返回 000，播放器读不到索引就黑屏/转圈。
    // /vlk.php 用页面里的 vbG / vbGT 令牌换取一条完整地址（实测尾部 206）。
    const page = pageUrl;
    try {
      const live = fetchPlayUrl(html, page);
      const page_srcs = decodeSources(html).map(function (u) {
        return u.replace(/^(https?:\/\/[^\/]+)\/\//, '$1/');
      });
      // 主线路放最前，页面里的其它源作为备用线路
      const all = [];
      if (live) all.push(live);
      for (const u of page_srcs) if (all.indexOf(u) < 0) all.push(u);
      if (all.length) {
        host.cacheSet('srcs:' + key, JSON.stringify({
          urls: all,
          expiresMs: tokenExpiryMs(all[0]),
          durationMs: parseRuntimeMs(html)
        }), 15 * 60 * 1000);
      }
    } catch (e) { host.log('91porn 取播放地址失败: ' + e.message); }

    const drama = toDrama({ sourceId: key, title: meta.title, cover: meta.poster, duration: meta.duration });
    // 抓不到真标题就别写，让 App 保留列表页显示过的那个
    if (!meta.title) {
      delete drama.title;
      delete drama.name;
    }
    // 详情页「添加时间: 2026-11-19」→ onlineDate，UI 显示在发行/时间一栏。
    const added = String(html || '').match(/添加时间\s*:?\s*(?:<[^>]*>\s*)*([0-9]{4}-[0-9]{2}-[0-9]{2})/);
    if (added) drama.onlineDate = added[1];
    const author = authorOf(html, key);
    if (author) {
      drama.author = author.author;
      if (author.authorId) drama.authorId = author.authorId;
      if (author.authorUrl) drama.authorUrl = author.authorUrl;
      host.log('91作者 v3.3.6: ' + author.author + (author.authorId ? ' (UID ' + author.authorId + ')' : ' (无 UID)'));
    } else {
      const why = authorDiagShort(html);
      // 临时诊断：直接写在简介里，装了旧版 App 也能看见
      drama.desc = (drama.desc ? drama.desc + ' · ' : '') + '作者未识别[' + why + ']';
      host.log('91作者 v3.3.6: 未取到（' + why + '；' + authorDiag(html) + '）');
    }
    const chapter = {
      id: host.chapterId(key, 'video'),
      source: host.source,
      title: meta.title || '正片',
      currentEpisode: 1,
      pageUrl: page,
      referer: page
    };
    return { drama: drama, chapters: [chapter] };
  },

  // 作者二级页：/uvideos.php?UID=N 翻页列出该作者的全部作品。
  // 有 UID 走作者页；拿不到 UID（只有名字）时按名字搜索兜底。
  author(authorId, authorName, page) {
    const id = String(authorId == null ? '' : authorId).replace(/[^A-Za-z0-9_\-]/g, '');
    const name = clean(authorName || '').replace(/\s+/g, ' ').trim();
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
    const seen = {};

    function pack(list, url) {
      const out = [];
      for (const it of list) {
        if (!it || !it.sourceId || seen[it.sourceId]) continue;
        seen[it.sourceId] = 1;
        const d = toDrama(it);
        if (name || id) {
          d.author = name || ('UID ' + id);
          if (id) d.authorId = id;
          if (url) d.authorUrl = url;
        }
        out.push(d);
      }
      return out;
    }

    if (id) {
      const url = SITE + '/uvideos.php?UID=' + id;
      try {
        const html = get(url + (n > 1 ? '&page=' + n : ''));
        let items = pack(parseCards(html), url);
        if (!items.length) items = pack(parseLooseCards(html), url);
        if (items.length) {
          // 作者页每页只有 5~8 条，靠「Videos 9-16 of 67」判断还有没有下一页。
          // 解析不到这段文案时，以前用「条数 >= 5」猜成「还有更多」，结果作者
          // 只有 7 个作品也会提示「继续上滑加载更多」、滑下去却没有东西（用户
          // 实际遇到的矛盾）。改成看页面里有没有指向下一页的链接：没有就是到底了。
          const range = /Videos?\s+\d+\s*-\s*(\d+)\s+of\s+(\d+)/i.exec(html) ||
            /视频\s*\d+\s*-\s*(\d+)\s*\/\s*(\d+)/.exec(html);
          let more;
          if (range) {
            more = Number(range[1]) < Number(range[2]);
          } else {
            more = new RegExp('[?&]page=' + (n + 1) + '(?:["\'&#\\s]|$)').test(html);
          }
          return { items: items, hasMore: more };
        }
      } catch (e) {
        host.log('91作者页失败: ' + e.message);
      }
    }

    if (name && n <= 1) {
      try {
        const html = get('/search_result.php?search_id=' + encodeURIComponent(name) + '&search_type=search_videos');
        let items = pack(parseCards(html), '');
        if (!items.length) items = pack(parseLooseCards(html), '');
        if (items.length) return { items: items, hasMore: items.length >= 20, warning: '按作者名搜索' };
      } catch (e) {
        host.log('91作者名搜索失败: ' + e.message);
      }
    }
    return { items: [], hasMore: false };
  },

  resolveMedia(task) {
    // DramaID 形如 "p91:<viewkey>"，Chapter.ID 形如 "p91:<viewkey>:video"，两种都兜住
    let key = '';
    const fromDrama = String((task && task.dramaId) || '').split(':');
    if (fromDrama.length >= 2 && /^[0-9a-f]{12,32}$/.test(fromDrama[1])) key = fromDrama[1];
    if (!key) {
      const fromChapter = String((task && task.chapter && task.chapter.id) || '').split(':');
      if (fromChapter.length >= 2) key = String(fromChapter[1]).trim();
    }
    if (!key) throw new Error('无法确定视频 ID');

    // 用列表页里带 c= 参数的完整链接（裸 viewkey 会被 Cloudflare 403）。
    const page = detailUrl(key);
    const now = Date.now();

    // ① 2 分钟内的重复播放：直接复用成品，0 请求
    try {
      const ready = host.cacheGet('ready:' + key);
      if (ready) {
        const m = JSON.parse(ready);
        const expires = Number(m.expiresMs || 0);
        if (m.url && (expires === 0 || expires > now + 30000)) {
          const cachedMedia = mediaOf(m.url, page, Number(m.durationMs || 0));
          if (m.variants && m.variants.length) cachedMedia.variants = m.variants;
          return cachedMedia;
        }
      }
    } catch (e) { /* 忽略 */ }

    // ② 详情页缓存下来的地址：主线路 + 备用线路
    // App 原生支持多线路：播放失败会自动切到 variants 里的下一条，
    // 日志里显示「线路=1/2」→「线路=2/2」。
    try {
      const cached = host.cacheGet('srcs:' + key);
      if (cached) {
        const c = JSON.parse(cached);
        const expires = Number(c.expiresMs || 0);
        const list = (c.urls && c.urls.length) ? c.urls : (c.url ? [c.url] : []);
        if (list.length && (expires === 0 || expires > now + 30000)) {
          // 这里还在 ③ 之前，只能用上面算出来的 page，不能用后面才定义的 pageUrl。
          const media = mediaWithRoutes(list, page, Number(c.durationMs || 0));
          rememberReady(key, media);
          return media;
        }
      }
    } catch (e) { /* 忽略 */ }

    // ③ 兜底：缓存没有或地址过期，现拉一次详情页
    const loaded = fetchDetailPage(key);
    const html = loaded.html;
    const pageUrl = loaded.url;
    const urls = decodeSources(html);
    if (!urls.length) {
      // 先判断是不是登录限制（游客看 7 天内的新视频），再退到通用报错。
      requireLogin(html, 'resolve 无播放地址');
      // 200 但内容被注释包住的空壳页：登记给 WebView 重抓，不要当成「已下架」。
      if (isEmptyShell(html)) {
        askWebView(page);
        try {
          host.log('91porn 播放页被站点屏蔽（内容在注释里），已登记交给 WebView 重抓：' + key);
        } catch (e) { /* 忽略 */ }
        throw new Error('91porn 页面被站点屏蔽（内容被注释），已请应用用浏览器重新抓取，请稍等后点重试');
      }
      try {
        host.log('91porn 没解析到播放地址，页面诊断：' + describePage(html));
      } catch (e) { /* 忽略 */ }
      // 空正文（len=0）是站点瞬时抖动，不要带「人机验证」字样——
      // 那会误触发 App 全局重抓（连其它站的 pending URL 一起抓）并弹出
      // 一直转圈的「验证中…」。只登记本页供后续 WebView 预抓，提示用户重试。
      if (!html || html.length === 0) {
        askWebView(page);
        throw new Error('91porn 页面暂时返回空内容，请点「重试」或稍后再试');
      }
      // 不是限制页却也没有地址：视频下架、或整页被 Cloudflare 拦住。
      if (looksBlocked(html)) {
        throw new Error('91porn 被 Cloudflare 拦住了，需要人机验证：请点「去验证」过一下再重试');
      }
      // 到这一步已经确认「页面上没有任何播放地址」，此时正文里出现「登录」多半
      // 就是登录墙（措辞可能和站点那句标准提示不一样）。这里放宽是安全的：
      // 正常能播的视频根本不会走到这个分支，不会误伤。
      const head = clean(String(html || '').slice(0, 4000));
      if (/登录|登錄|login|sign\s*in/i.test(head)) {
        throw new Error(
          '91porn 这个视频需要登录后才能观看，需要人机验证式登录：请点「去验证」，在打开的页面里登录 91porn 账号后点「完成」，再重试。'
        );
      }
      throw new Error('91porn 页面里没有找到播放地址，可能视频已下架');
    }

    //   带 &f=  → HTTP 206 直接返回正片；不带 → 302 跳去提示片
    //   双斜杠 //mp43/ 在代理下会被改写成非法请求，必须修掉
    const list = urls.map(function (u) { return u.replace(/^(https?:\/\/[^\/]+)\/\//, '$1/'); });
    const durationMs = parseRuntimeMs(html);

    const live = fetchPlayUrl(html, pageUrl);
    const routes = [];
    if (live) routes.push(live);
    for (const u of list) if (routes.indexOf(u) < 0) routes.push(u);
    if (!routes.length) throw new Error('页面里没有可用的播放地址');

    try {
      host.cacheSet('srcs:' + key, JSON.stringify({
        urls: routes,
        expiresMs: tokenExpiryMs(routes[0]),
        durationMs: durationMs
      }), 15 * 60 * 1000);
    } catch (e) { /* 忽略 */ }

    const media = mediaWithRoutes(routes, page, durationMs);
    rememberReady(key, media);
    return media;
  }
};

// 地址里的 e=<epoch 秒> 就是失效时间
function tokenExpiryMs(url) {
  const m = String(url).match(/[?&]e=(\d{9,11})/);
  if (!m) return 0;
  const seconds = Number(m[1]);
  return seconds > 1000000000 ? seconds * 1000 : 0;
}

// 详情页的时长有两种标签：英文 "Runtime: <span class=video-info-span>00:15:30</span>"、
// 中文 "时长: <span class=video-info-span>00:01:43</span>"。
// 只匹配英文会拿到 0，导致 HLS 列表里的 EXTINF/TARGETDURATION 变成占位值。
function parseRuntimeMs(html) {
  let raw = '';
  const byLabel = html.match(/(?:Runtime|时长)\s*:\s*(?:<[^>]*>\s*)*([0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)/);
  if (byLabel) raw = byLabel[1];
  if (!raw) {
    const bySpan = html.match(/class="video-info-span"[^>]*>\s*([0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)/);
    if (bySpan) raw = bySpan[1];
  }
  if (!raw) return 0;
  const parts = raw.split(':').map(Number);
  let seconds = 0;
  if (parts.length === 3) seconds = parts[0] * 3600 + parts[1] * 60 + parts[2];
  else if (parts.length === 2) seconds = parts[0] * 60 + parts[1];
  return seconds * 1000;
}


// 直接给 MP4，不包 HLS。
// 教训来自 viral：HLS 的分片是原子的，单段 HLS 等于「整个文件 = 一个分片」，
// 91porn 一个视频几十到几百 MB，播放器必须从头缓冲，表现就是「一直转圈、播不出来」。
// MP4 走 HTTP Range，拖到哪取哪，seek 是瞬间的。
function mediaOf(url, page, durationMs) {
  const single = String(url).replace(/^(https?:\/\/[^\/]+)\/\//, '$1/');
  const media = {
    url: single,
    referer: page,
    quality: 720,
    durationMs: durationMs,
    credentials: {
      referer: page,
      origin: SITE,
      // 用解登录/过验证时的真实 UA：站点把会话绑在这个 UA 上，换成 Chrome 会被判未登录。
      userAgent: uaOf()
    }
  };
  const expiresMs = tokenExpiryMs(single);
  if (expiresMs > 0) media.credentials.expiresMs = expiresMs;
  return media;
}
// 记住成品，2 分钟内重复播放直接拿
function rememberReady(key, media) {
  try {
    host.cacheSet('ready:' + key, JSON.stringify({
      url: media.url,
      playlist: media.playlist,
      variants: media.variants || null,
      durationMs: media.durationMs || 0,
      expiresMs: (media.credentials && media.credentials.expiresMs) || 0
    }), 2 * 60 * 1000);
  } catch (e) { /* 忽略 */ }
}


// 调 /vlk.php 换一条完整可播的地址。
// 页面里的内联脚本是这么干的：
//   var vbG="…", vbGV=<id>, vbGT="…";
//   POST /vlk.php  body = JSON.stringify({g:vbG,t:vbGT,ev:"touchstart",op:…,gl:WebGL…,…})
//   → {"u":"https://…/xxx.mp4?…","ty":"video/mp4"}
// 指纹字段按 iOS Safari 手机填（服务端实测接受），换取到的地址尾部可读（HTTP 206）。
function fetchPlayUrl(html, page) {
  const g = (html.match(/vbG\s*=\s*"([^"]+)"/) || [])[1];
  const t = (html.match(/vbGT\s*=\s*"([^"]+)"/) || [])[1];
  if (!g || !t) return '';
  const fingerprint = {
    g: g,
    t: t,
    ev: 'touchstart',
    op: 3500,          // 打开页面到点击的毫秒数
    mc: 0, tc: 1, sc: 2, kc: 0,
    wd: 0,             // 不是自动化
    gl: 'ANGLE (Apple, Apple GPU, OpenGL ES 3.0)',
    sg: 0,             // 不是软件渲染
    nc: 0,
    pl: 0, lg: 2,
    ow: 390, oh: 844, sw: 390, sh: 844,
    tz: -480
  };

  try {
    const postHeaders = {
      'User-Agent': uaOf(),
      'Referer': page,
      'Origin': SITE,
      'Content-Type': 'text/plain',
      'Accept': '*/*'
    };
    const postCookie = cookieOf();
    if (postCookie) postHeaders['Cookie'] = postCookie;
    const res = host.fetch({
      method: 'POST',
      url: SITE + '/vlk.php',
      timeoutMs: 12000,
      headers: postHeaders,
      body: JSON.stringify(fingerprint)
    });
    if (res.status !== 200) {
      try { host.log('91porn /vlk.php 返回 HTTP ' + res.status); } catch (e) { /* 忽略 */ }
      return '';
    }
    let json = null;
    try { json = JSON.parse(res.body || '{}'); } catch (e) { return ''; }
    if (!json || !json.u) {
      try { host.log('91porn /vlk.php 响应里没有地址：' + String(res.body || '').slice(0, 120)); } catch (e) { /* 忽略 */ }
      return '';
    }
    return String(json.u).replace(/^(https?:\/\/[^\/]+)\/\//, '$1/');
  } catch (e) {
    return '';
  }
}


// 构造「主线路 + 备用线路」。
// App 的 app_playback_routes.go 会把 media 和 media.Variants 都注册成线路，
// 播放失败时按顺序切换（Dart 日志：「正在切换备用线路」/「线路=2/2」）。
function hostOf(url) {
  const m = String(url || '').match(/^https?:\/\/([^\/]+)/);
  return m ? m[1].toLowerCase() : '';
}

function mediaWithRoutes(urls, page, durationMs) {
  const main = mediaOf(urls[0], page, durationMs);
  // 同一个 CDN 上的第二个地址（只是 token 不同）没有切换价值，
  // 切过去照样失败，还白白多等一次退避，所以按域名去重。
  const seen = {};
  seen[hostOf(urls[0])] = 1;
  const variants = [];
  for (let i = 1; i < urls.length; i++) {
    if (!urls[i]) continue;
    const host = hostOf(urls[i]);
    if (seen[host]) continue;
    seen[host] = 1;
    variants.push(mediaOf(urls[i], page, durationMs));
  }
  if (variants.length) main.variants = variants;
  return main;
}
