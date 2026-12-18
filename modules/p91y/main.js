// 91porny（九色）站源模块 · 小果影视 模块 API 1
//
//   列表  /{cate}?page={n}      cate: vod 精品 / video 视频 / videos 蝌蚪 / swag / madou
//   搜索  /search?keywords={kw}&page={n}
//   详情  /vod/view/{code}  或  /video/view/{code}
//   播放  详情页 <video id="video-play" data-src="…index.m3u8?t=&m=">（HLS，无加密，分片小）
//
// 做法与已验证的模块一致：
//   · chapter.videoUrl 用占位符（p91y-play://）
//   · 播放信息在详情页阶段用 host.prepareWebMedia 预处理好并缓存 → 点播放零请求
//   · 拿不到封面时返回空字符串，绝不返回坏地址（否则会把列表封面覆盖成空白）
//
// 模块函数必须同步。

const SITE = 'https://91porny.com';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const HEADERS = {
  'User-Agent': UA,
  'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8'
};

// 注意：站点还有一个「视频」分类（/video），但它 100% 是 /video/viewhd/，
// 属于 VIP 内容，游客只拿到 ~10 秒的预告片（hlsd/js* 路径），点了必然播不出来。
// 所以这里不提供该分类，并在解析时过滤掉 viewhd 条目。
const CATEGORIES = [
  { id: 'vod', name: '精品' },
  { id: 'videos', name: '蝌蚪' },
  { id: 'swag', name: 'SWAG' },
  { id: 'madou', name: '麻豆' }
];

function clean(s) {
  return String(s == null ? '' : s)
    .replace(/<[^>]*>/g, '')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function get(path, referer, allowEmpty) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  const headers = {};
  for (const k in HEADERS) headers[k] = HEADERS[k];
  headers['Referer'] = referer || SITE + '/';
  const request = { method: 'GET', url: url, headers: headers };
  // 站点「无搜索结果」页返回 HTTP 404，但正文是完整的「没有找到相关视频」
  // 空结果页（不是错误页）。必须在这里就声明 anyStatus，让底层把状态码和
  // 正文一起交回来 —— 否则 Go 层遇到非 2xx 会直接抛错，模块根本没机会判断
  // 这是否是正当的空结果页（症状：搜索无结果时界面直接报「HTTP 404」）。
  if (allowEmpty) request.anyStatus = true;
  const res = host.fetch(request);
  if (res.blocked) throw new Error('91porny 要求浏览器验证或拒绝了请求');
  if (res.status === 403) throw new Error('91porny 拦了请求（403）');
  // 搜索场景放行「404 + 完整空结果页」，交给 parseCards 得到空结果；
  // 其它场景仍按 4xx 报错，避免把真正失效的详情页当空列表。
  if (allowEmpty && res.status === 404 &&
      /没有找到相关视频|沒有找到相關視頻|未找到相关内容|没有找到.*视频|not found/i.test(res.body || '')) {
    return res.body || '';
  }
  if (res.status < 200 || res.status >= 400) throw new Error('91porny 返回 HTTP ' + res.status);
  return res.body || '';
}

// 卡片：<div class="video-elem">
//   <a href="/vod/view/{code}"><div class="img" style="background-image: url('封面')"></div>
//     <small class="layer">时长</small></a>
//   <a class="title …" href="/vod/view/{code}">标题</a>
//   …作者 / 播放量…
// 页面里混着广告卡（外链 alicdn gif），只认 /{vod|video|videos}/view/ 的链接。
function parseCards(html) {
  const out = [];
  const seen = {};
  // 同一视频在站点挂多个 code（同标题、不同 hash）会重复显示，
  // 所以除了按 code 去重，再按标题去重（保留先出现的那个 code）。
  const seenTitle = {};
  const parts = html.split(/<div class="video-elem[^"]*">/);
  for (let i = 1; i < parts.length; i++) {
    const seg = parts[i];
    // 各分类的详情页路径不一样：/vod/view/、/video/view/、/video/viewhd/、
    // /videos/view/{id}/{slug}/ —— 统一按「种类/动作/后面一串」抓。
    const link = seg.match(/href="\/((?:vod|video|videos)\/(?:view|viewhd)\/[^"#?]+)"/);
    if (!link) continue;
    const code = link[1].replace(/\/+$/, '');
    // viewhd = VIP 预览（只有 ~10 秒预告），直接跳过
    if (code.indexOf('video/viewhd/') === 0) continue;
    if (seen[code]) continue;

    const titleM = seg.match(/<a[^>]*class="title[^"]*"[^>]*>([\s\S]*?)<\/a>/);
    let title = titleM ? clean(titleM[1]) : '';
    if (!title) continue;
    // 站点偶尔把「视频正在转码」这类占位卡混进结果，不是真视频，跳过。
    if (/正在转码|转码中|轉碼中|正在處理|处理中|processing|transcod/i.test(title)) continue;
    // 同标题不同 code 是同一部片，只保留先出现的一条。
    const titleKey = title.toLowerCase();
    if (seenTitle[titleKey]) continue;

    seen[code] = 1;
    seenTitle[titleKey] = 1;
    // 封面有两种写法：
    //   精品/蝌蚪类：<div class="img" style="background-image: url('https://…png')">
    //   高清类    ：<img class="img" src="//int.ucloud165.xyz/thumb/….jpg">
    let cover = '';
    const bg = seg.match(/background-image:\s*url\('([^']+)'\)/);
    if (bg) cover = bg[1];
    else {
      const img = seg.match(/<img[^>]+class="img"[^>]+src="([^"]+)"/) || seg.match(/<img[^>]+src="([^"]+)"/);
      if (img) cover = img[1];
    }
    cover = String(cover).replace(/&amp;/g, '&');
    if (cover.indexOf('//') === 0) cover = 'https:' + cover;
    const dur = seg.match(/<small class="layer">([^<]*)<\/small>/);
    out.push({
      sourceId: code,
      title: title,
      cover: cover,
      duration: dur ? clean(dur[1]) : ''
    });
  }
  return out;
}

// 取一页搜索结果，并区分「正当的空结果页」和「空壳页（挑战/未加载完）」。
// 空壳页若当成空结果，界面会显示「没有该结果」，多刷几次又冒出来；
// 抛错让 App 走「搜索失败→去验证→重试」。
function searchCards(keyword, page) {
  const body = get('/search?keywords=' + encodeURIComponent(keyword) + '&page=' + page, SITE + '/', true);
  const items = parseCards(body || '');
  if (!items.length && !/没有找到相关视频|沒有找到相關視頻|未找到相关内容|没有找到.*视频|not found/i.test(body || '')) {
    throw new Error('91porny 搜索结果暂不可用，请重试或去验证');
  }
  return items;
}

// 原词 0 条时的降级重搜。
// 站点搜索是「把整个输入串拿到标题里找连续相同的一段」，不分词，也没有长度
// 上限（实测 13 字照样能命中）。所以只要差一个字、或中间多一个「与」把整串
// 连起来，就一条都搜不到。例：搜「出轨人妻与老公语音通话」0 条，但标题写的
// 是「出轨人妻与老公外音通话」——差一个「语/外」。这时按比例截短（连续子串
// 越短越容易命中）或去掉虚词，往往能捞回原本想找的那批。
// 最多再试 3 次，命中即停；降级期间的网络/验证错误直接跳过，不影响原结果。
function searchWithFallback(keyword, page) {
  const chars = keyword.split('');
  const candidates = [];
  const ratios = [2 / 3, 1 / 2, 1 / 3];
  for (const ratio of ratios) {
    const size = Math.max(3, Math.round(chars.length * ratio));
    if (size >= chars.length) continue;
    const cut = chars.slice(0, size).join('').trim();
    if (cut.length >= 3) candidates.push(cut);
  }
  const stripped = keyword.replace(/[与和跟及、，,\s]+/g, ' ').replace(/\s+/g, ' ').trim();
  if (stripped && stripped !== keyword && stripped.length >= 3) candidates.push(stripped);
  const tried = {};
  tried[keyword] = 1;
  let attempts = 0;
  for (const cand of candidates) {
    if (tried[cand]) continue;
    tried[cand] = 1;
    if (attempts >= 3) break;
    attempts++;
    try {
      const items = searchCards(cand, page);
      if (items.length) return items;
    } catch (e) { /* 降级途经的失败直接跳过，保留原词的空结果 */ }
  }
  return [];
}

// ── 作者 / 上传者 ──────────────────────────────────────────────
// 关键教训：详情页里除了「本视频的作者」，还有推荐位、侧栏、其他卡片，
// 它们同样带作者链接。按「页面里第一个匹配」取会稳定取到站方固定的推荐位，
// 表现就是「每个视频点进去都是同一个作者、都是那几条作品」。
// 所以这里的做法是：
//   1) 先把「本视频的信息区」截出来（标题附近 → 相关推荐/评论之前）；
//   2) 在信息区里优先认「带作者类名的区块」和「作者标签 + 链接/文本」；
//   3) 认不到就在信息区里按出现次数投票，出现两次以上的才算；
//   4) 信息区没有才看全页，且必须明显胜出（≥3 次且多于其他候选之和）;
//   5) 最后才用结构化数据。全都不满足就返回 null（宁可没有，也不能全站同一个人）。

const AUTHOR_LINK_RE = /<a[^>]+href="([^"]*(?:\/model\/|\/pornstars?\/|\/profiles?\/|\/channels?\/|\/users?\/|\/uvideos\.php\?UID=|\/author\/|\/uploader\/|\/member\/)[^"]*)"[^>]*>([\s\S]{0,160}?)<\/a>/gi;

// 本视频的信息区：从标题前后开始，到「相关推荐 / 评论 / 标签」为止。
// 作者块有的模板在标题上方，所以起始位置往前多留 3000 字符。
function infoRegion(html) {
  if (!html) return '';
  let start = 0;
  const t = html.search(/<h1[\s>]|video-title|videoTitle|id="viewvideo-title"|class="[^"]*(?:video-detail|video-info)[^"]*"/i);
  if (t > 0) start = Math.max(0, t - 3000);
  const tail = html.slice(start);
  const c = tail.search(/相关视频|相關視頻|猜你喜欢|猜你喜歡|推荐视频|推薦視頻|相關推薦|related-videos|id="related"|comments?|评论|評論|留言|id="video-tags"/i);
  if (c > 0) return tail.slice(0, c);
  return tail;
}

function hostAbsolute(href) {
  const h = String(href == null ? '' : href).trim();
  if (!h) return '';
  if (h.indexOf('//') === 0) return 'https:' + h;
  if (h.indexOf('http') === 0) return h;
  return SITE + (h.charAt(0) === '/' ? h : '/' + h);
}

function authorIdOf(href) {
  const s = String(href || '');
  let m = s.match(/[?&]UID=(\d+)/i);
  if (m) return m[1];
  m = s.match(/\/(?:model|pornstars?|profiles?|channels?|users?|author|uploader|member|u)\/([A-Za-z0-9\-_.]+)/i);
  return m ? m[1] : '';
}

// 列出所有作者链接（保留重复，重复次数就是投票数）
function authorCandidates(html) {
  const out = [];
  if (!html) return out;
  AUTHOR_LINK_RE.lastIndex = 0;
  let m;
  while ((m = AUTHOR_LINK_RE.exec(html)) !== null) {
    const name = clean(m[2]);
    if (!name) continue;
    const id = authorIdOf(m[1]);
    if (!id && !name) continue;
    out.push({ author: name, authorId: id, authorUrl: hostAbsolute(m[1]) });
  }
  return out;
}

// 投票：返回出现次数最多的候选，以及它的票数和总票数
function voteAuthor(list) {
  const buckets = {};
  for (const a of list) {
    const key = String(a.authorId || a.author).toLowerCase();
    if (!key) continue;
    if (!buckets[key]) buckets[key] = { info: a, n: 0, names: {} };
    buckets[key].n += 1;
    buckets[key].names[a.author] = (buckets[key].names[a.author] || 0) + 1;
  }
  let best = null;
  let total = 0;
  for (const key in buckets) {
    total += buckets[key].n;
    if (!best || buckets[key].n > best.n) best = buckets[key];
  }
  return { best: best, total: total };
}

// 信息区里按「作者标签 / 作者类名区块」精确取
function labeledAuthor(region) {
  if (!region) return null;
  let m;

  m = region.match(/class="(?:[^"]*\s)?(?:author|uploader|video-user|user-info|model|pornstar|channel)[^"]*"[\s\S]{0,200}?<a[^>]+href="([^"]+)"[^>]*>([\s\S]{0,160}?)<\/a>/i);
  if (m) {
    const name = clean(m[2]);
    if (name) return { author: name, authorId: authorIdOf(m[1]), authorUrl: hostAbsolute(m[1]) };
  }

  m = region.match(/(?:作者|上传者|上传|发布者|UP主|up主|主演|演员|模特|女优|Owner|Uploader|Author|Uploaded\s*by|Model|Pornstar|Starring)\s*[:：]?\s*(?:<\/?[a-z][^>]*>\s*)*<a[^>]+href="([^"]+)"[^>]*>([\s\S]{0,160}?)<\/a>/i);
  if (m) {
    const name = clean(m[2]);
    if (name) return { author: name, authorId: authorIdOf(m[1]), authorUrl: hostAbsolute(m[1]) };
  }

  m = region.match(/(?:作者|上传者|发布者|UP主|up主|主演|演员|模特|女优|Owner|Uploader|Uploaded\s*by)\s*[:：]\s*(?:<\/?[a-z][^>]*>\s*)*([^<\r\n]{1,40})/i);
  if (m) {
    const name = clean(m[1]);
    if (name && name.length <= 30 && name.indexOf('/') < 0 && name.indexOf('http') < 0) {
      return { author: name, authorId: '', authorUrl: '' };
    }
  }
  return null;
}

// 投票结果属于弱证据：如果连续好几个不同的视频都投给同一个作者，
// 基本可以断定取到的是站方固定的推荐位，直接丢弃（宁可没有作者，也不能全站同一个人）。
function authorHistoryLooksBroken(key, info) {
  if (!info || !key) return false;
  const sig = String(info.authorId || info.author).toLowerCase();
  let hist = [];
  try { hist = JSON.parse(String(host.loadState('author-hist') || '[]')); } catch (e) { hist = []; }
  if (!hist || typeof hist.length !== 'number') hist = [];
  const distinct = {};
  for (const h of hist) {
    if (h && h.a === sig && h.k) distinct[h.k] = 1;
  }
  if (!distinct[key] && Object.keys(distinct).length >= 3) {
    try { host.log('作者疑似固定推荐位，已丢弃: ' + sig); } catch (e) { /* 忽略 */ }
    return true;
  }
  hist.unshift({ k: key, a: sig });
  if (hist.length > 12) hist = hist.slice(0, 12);
  try { host.saveState('author-hist', JSON.stringify(hist)); } catch (e) { /* 忽略 */ }
  return false;
}

function parseAuthor(html, key) {
  if (!html) return null;
  const region = infoRegion(html);

  // ① 信息区里的作者标签 / 作者区块（最贴近本视频）
  const labeled = labeledAuthor(region);
  if (labeled) return labeled;

  // ② 结构化数据：VideoObject 的 author 通常就是本条视频的作者。
  //    页面里出现多次就不可信（可能是推荐列表的 ItemList），跳过。
  const lds = html.match(/"author"\s*:\s*\{[^}]{0,300}?"name"\s*:\s*"([^"]{1,60})"/gi) || [];
  if (lds.length === 1) {
    const nm = lds[0].match(/"name"\s*:\s*"([^"]{1,60})"/i);
    if (nm) {
      const name = clean(nm[1]);
      if (name) return { author: name, authorId: '', authorUrl: '' };
    }
  }

  // ③ 信息区内投票。
  // 关键：信息区是「本条视频自己的信息块」（已在 相关视频/留言 之前截断），
  // 里面通常只会出现本条作者。所以「区内只有一个作者」就足够认定，不必要求
  // 出现两次 —— 否则会落到下面的全页投票，被推荐位里高频的合集作者压过去。
  // 实例：本条作者 nulixuexi 在信息区只出现 1 次，而推荐位的「九色国产」全页
  // 出现 24 次，全页投票必然选错，界面就显示成「九色国产」。
  const regionCands = authorCandidates(region);
  const regionKeys = {};
  for (const a of regionCands) {
    const k = String(a.authorId || a.author).toLowerCase();
    if (k) regionKeys[k] = 1;
  }
  if (Object.keys(regionKeys).length === 1) {
    const only = regionCands[0];
    if (!authorHistoryLooksBroken(key, only)) return only;
  }
  const inRegion = voteAuthor(regionCands);
  if (inRegion.best && inRegion.best.n >= 2) {
    if (authorHistoryLooksBroken(key, inRegion.best.info)) return null;
    return inRegion.best.info;
  }

  // ④ 全页的作者标签 / 作者区块（信息区截取不准时的补救），但要确认全页也是同一个人
  const labeledAll = labeledAuthor(html);
  if (labeledAll) {
    const key = String(labeledAll.authorId || labeledAll.author).toLowerCase();
    const all = authorCandidates(html);
    const same = all.filter(function (a) { return String(a.authorId || a.author).toLowerCase() === key; }).length;
    if (all.length === 0 || same >= 1) return labeledAll;
  }

  // ⑤ 全页投票：必须明显胜出（≥3 次，且多于其他候选之和）
  const whole = voteAuthor(authorCandidates(html));
  if (whole.best && whole.best.n >= 3 && whole.best.n > (whole.total - whole.best.n)
      && !authorHistoryLooksBroken(key, whole.best.info)) {
    return whole.best.info;
  }

  return null;
}

function toDrama(item) {
  const title = item.title || item.sourceId;
  const drama = {
    id: host.dramaId(item.sourceId),
    source: host.source,
    sourceId: item.sourceId,
    title: title,
    name: title,
    durationText: item.duration || '',
    desc: '',
    intro: '',
    cover: item.cover || '',
    totalEpisode: 1
  };
  if (item.author) {
    drama.author = item.author;
    if (item.authorId) drama.authorId = item.authorId;
    if (item.authorUrl) drama.authorUrl = item.authorUrl;
  }
  return drama;
}

function pageOf(key) {
  const k = String(key || '').trim().replace(/^\/+/, '').replace(/\/+$/, '');
  if (!k) throw new Error('缺少视频编号');
  if (/^(?:vod|video|videos)\/(?:view|viewhd)\//.test(k)) return { path: k, url: SITE + '/' + k };
  // 只有编号时默认走精品详情页
  return { path: 'vod/view/' + k, url: SITE + '/vod/view/' + k };
}

// 从详情页取出 m3u8 地址
function mediaOf(html) {
  const tags = html.match(/<video[^>]*>/gi) || [];
  for (const tag of tags) {
    if (tag.indexOf('video-play') < 0 && tag.indexOf('m3u8') < 0) continue;
    const src = (tag.match(/data-src="([^"]+)"/) || [])[1];
    if (src) {
      let url = src.replace(/&amp;/g, '&');
      if (url.indexOf('//') === 0) url = 'https:' + url;
      return url;
    }
  }
  const direct = html.match(/https?:\/\/[^"'\s<>]+\.m3u8[^"'\s<>]*/);
  return direct ? direct[0].replace(/&amp;/g, '&') : '';
}

// 这个站有两种片源：
//   · 精品（/vod）→ 真 HLS（index.m3u8，分片小）
//   · 蝌蚪/SWAG/部分麻豆（/videos、/video/viewhd）→ KVS 的 MP4 直链
// MP4 在 App 里的直读路径不稳（黑屏/连接被重置），所以按已验证的办法
// 包成「单段 HLS」，让播放器走 HLS 分支；时长从页面 video:duration 取。
function mp4DurationMs(html) {
  return durationSecondsOf(html) * 1000;
}

// 详情页时长（铁律：时长统一给 durationText，界面才读得到）
// 站上三种写法都要认：content="3397"（秒）、content="00:02:18"、JSON-LD "PT56M37S"。
// 注意：JSON-LD 的 ISO 8601（PT12M18S）精确到秒，必须优先；video:duration 在
// 部分页面单位是「分钟」（实测 content="12" 实为 12 分 18 秒），直接当秒会把
// 12 分钟的视频显示成 00:12。所以 ISO 全页只出现一次时才采信它。
function durationSecondsOf(html) {
  const isoAll = html.match(/"duration"\s*:\s*"PT[^"]*"/g) || [];
  if (isoAll.length === 1) {
    const iso = isoAll[0].match(/PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?/);
    if (iso) {
      const sec = Number(iso[1] || 0) * 3600 + Number(iso[2] || 0) * 60 + Number(iso[3] || 0);
      if (sec > 0) return sec;
    }
  }
  const m = html.match(/property="video:duration"[^>]*content="([^"]+)"/);
  if (m) {
    const raw = String(m[1]).trim();
    if (/^\d+$/.test(raw)) return Number(raw);
    if (/^\d+(:\d+){1,2}$/.test(raw)) {
      const parts = raw.split(':').map(Number);
      return parts.length === 3
        ? parts[0] * 3600 + parts[1] * 60 + parts[2]
        : parts[0] * 60 + parts[1];
    }
  }
  return 0;
}

function formatDuration(total) {
  const sec = Math.max(0, Math.round(total));
  const h = Math.floor(sec / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = sec % 60;
  const pad = (n) => (n < 10 ? '0' : '') + n;
  return h > 0 ? h + ':' + pad(m) + ':' + pad(s) : pad(m) + ':' + pad(s);
}

function prepareMedia(html, pageUrl) {
  const url = mediaOf(html);
  if (!url) throw new Error('91porny 詳情頁沒有播放地址');

  if (/\.m3u8(\?|$)/i.test(url)) {
    return host.prepareWebMedia({ url: url, referer: pageUrl, quality: 720 }, '91porny');
  }

  // MP4：直接交给播放器（不走 HLS 包装）
  // 以前包成「单段 HLS」，整片被当成一个分片，快进时播放器只能从片头重读，
  // 几十上百 MB 的片子要缓冲十几秒才出画面。实测这个 CDN 的 MP4 支持 Range
  // （远端返回 206，中段 1MB 约 2.5 秒），且文件是 faststart（moov 在头部），
  // 直读后 seek 只需拉目标位置附近的数据，快进基本秒开。
  const durationMs = mp4DurationMs(html);
  return { url: url, durationMs: durationMs, referer: pageUrl, quality: 720 };
}

function cacheKey(key) {
  return 'ready:' + key;
}

module.exports = {
  validCategory(category) {
    return !category || category === 'new' || CATEGORIES.some(function (e) { return e.id === category; });
  },

  categories() {
    return CATEGORIES;
  },

  catalogPage(page, category) {
    if (!this.validCategory(category)) throw new Error('沒有分類 ' + category);
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
    const cate = (!category || category === 'new') ? 'vod' : category;
    const raw = parseCards(get('/' + cate + '?page=' + n));
    // 缓存标题/封面，打开详情页时不用再下载页面
    for (const it of raw) {
      try { host.cacheSet('card:' + it.sourceId, JSON.stringify({ title: it.title, cover: it.cover, duration: it.duration || '' }), 30 * 60 * 1000); } catch (e) { /* 忽略 */ }
    }
    return { items: raw.map(toDrama), hasMore: raw.length >= 15 };
  },

  search(page, query) {
    const kw = clean(query || '');
    if (!kw) return { items: [], hasMore: false };
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
    let raw = searchCards(kw, n);
    // 只有第 1 页才降级（本站搜索本身不分页），且短词不降级——太短的词
    // 再截就没意义了，还会搜出一堆不相关。
    if (!raw.length && n === 1 && kw.split('').length >= 5) {
      raw = searchWithFallback(kw, n);
    }
    for (const it of raw) {
      try { host.cacheSet('card:' + it.sourceId, JSON.stringify({ title: it.title, cover: it.cover, duration: it.duration || '' }), 30 * 60 * 1000); } catch (e) { /* 忽略 */ }
    }
    return { items: raw.map(toDrama), hasMore: false };
  },


  // App 点「作者」时调用。站点有真实作者主页 /author/{名字}，必须抓它，
  // 不能用作者名去 /search 全文搜索——搜索命中的是「标题里恰好带这个名字」
  // 的杂片，不是该作者的作品（表现就是点进作者看到一堆不相干的视频）。
  author(authorId, authorName, page) {
    const kw = clean(authorName || '') || String(authorId || '').trim();
    if (!kw) return { items: [], hasMore: false, warning: '缺少作者信息' };
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
    try {
      const raw = parseCards(get('/author/' + encodeURIComponent(kw) + '?page=' + n, SITE + '/'));
      const items = raw.map(function (it) {
        it.author = authorName || kw;
        if (authorId) it.authorId = authorId;
        return toDrama(it);
      });
      if (!items.length) return { items: [], hasMore: false, warning: '沒有搜到該作者的作品' };
      // 作者页每页 24 条，满 24 就认为还有下一页。
      return { items: items, hasMore: raw.length >= 15 };
    } catch (e) {
      return { items: [], hasMore: false, warning: e.message };
    }
  },

  detail(sourceId) {
    const key = String(sourceId || '').trim();
    if (!key) throw new Error('缺少视频编号');
    const page = pageOf(key);

    // 标题/封面优先用列表缓存（详情页秒开）
    let title = '';
    let cover = '';
    let cardDuration = '';
    try {
      const c = host.cacheGet('card:' + key);
      if (c) {
        const card = JSON.parse(c);
        title = card.title || '';
        cover = card.cover || '';
        cardDuration = card.duration || '';
      }
    } catch (e) { /* 忽略 */ }

    let html = '';
    try { html = get('/' + page.path, SITE + '/'); } catch (e) { html = ''; }

    // 作者只存在于详情页，所以这里总是抓一次；抓失败不影响打开（标题有列表缓存兜底）。
    let author = null;
    if (html) {
      author = parseAuthor(html, key);
      if (!author) host.log('91porny 詳情頁未解析到作者: ' + key);
      if (!title) {
        const t = html.match(/<title[^>]*>([\s\S]*?)<\/title>/);
        if (t) title = clean(t[1]).replace(/\s*[-–|]\s*91(?:porny|视频|自拍|PORNY)[\s\S]*$/i, '').trim();
        if (!title) {
          const og = html.match(/property="og:title"[^>]+content="([^"]*)"/);
          if (og) title = clean(og[1]);
        }
      }
      if (!cover) {
        const poster = html.match(/data-poster="([^"]+)"/);
        if (poster) cover = poster[1].replace(/&amp;/g, '&');
        if (!cover) {
          const og = html.match(/property="og:image:secure_url"[^>]+content="([^"]+)"/) || html.match(/property="og:image"[^>]+content="([^"]+)"/);
          if (og) cover = og[1].replace(/&amp;/g, '&');
        }
      }
      try { host.cacheSet('card:' + key, JSON.stringify({ title: title, cover: cover }), 30 * 60 * 1000); } catch (e) { /* 忽略 */ }
    }
    if (!title) title = key;

    // 详情页阶段把播放信息处理好并缓存（走官方 prepareWebMedia）
    try {
      if (!html) { try { html = get('/' + page.path, SITE + '/'); } catch (e) { html = ''; } }
      if (html) {
        const prepared = prepareMedia(html, page.url);
        host.cacheSet(cacheKey(key), JSON.stringify({
          url: prepared.url,
          playlist: prepared.playlist,
          durationMs: prepared.durationMs || 0
        }), 2 * 60 * 1000);
      }
    } catch (e) {
      host.log('91porny 详情页预取失败（播放时会重试）: ' + e.message);
    }

    const drama = {
      id: host.dramaId(key),
      source: host.source,
      sourceId: key,
      title: title,
      name: title,
      desc: '',
      intro: '',
      cover: cover,
      totalEpisode: 1
    };
    // 时长按铁律统一叫 durationText（以前只有列表项有，详情读不到）
    // 详情页没写时长时用列表卡片缓存兜底（麻豆这类页面就是这种情况）
    const durationSec = html ? durationSecondsOf(html) : 0;
    if (durationSec > 0) drama.durationText = formatDuration(durationSec);
    else if (cardDuration) drama.durationText = cardDuration;
    if (author) {
      drama.author = author.author;
      if (author.authorId) drama.authorId = author.authorId;
      if (author.authorUrl) drama.authorUrl = author.authorUrl;
    }
    return {
      drama: drama,
      chapters: [{
        id: host.chapterId(key, 'video'),
        source: host.source,
        title: '正片',
        currentEpisode: 1,
        videoUrl: 'p91y-play://' + key,
        pageUrl: page.url,
        referer: page.url
      }]
    };
  },

  resolveMedia(task) {
    let key = '';
    const fromDrama = String((task && task.dramaId) || '').split(':');
    if (fromDrama.length >= 2) key = fromDrama[1];
    if (!key) {
      const fromChapter = String((task && task.chapter && task.chapter.id) || '').split(':');
      if (fromChapter.length >= 3) key = fromChapter[1];
    }
    if (!key) throw new Error('無法確定視頻編號');
    const page = pageOf(key);

    // 详情页预取过：零请求
    // （MP4 直读没有 playlist，所以只要求 url 存在；以前要求 url+playlist 双满足，
    //   MP4 源永远命中不了缓存，每次点播放都要重新抓详情页）
    try {
      const ready = host.cacheGet(cacheKey(key));
      if (ready) {
        const m = JSON.parse(ready);
        if (m.url) {
          return {
            url: m.url,
            playlist: m.playlist || undefined,
            referer: page.url,
            quality: 720,
            durationMs: m.durationMs || 0,
            credentials: { referer: page.url, origin: SITE, userAgent: UA }
          };
        }
      }
    } catch (e) { /* 走现场取 */ }

    const html = get('/' + page.path, SITE + '/');
    return prepareMedia(html, page.url);
  }
};
