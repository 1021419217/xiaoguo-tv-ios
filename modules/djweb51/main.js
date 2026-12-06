// 51短剧（51djweb.com）站源模块 · 小果影视 模块 API 1
//
// 站点是「黄果系」的 H5 版（不是 App 版）：
//   首页    /                                        混合推荐（只当兜底）
//   分类    /ai-duanju/ /51-yuanchuang/ /ai-manju/ /ai-huanlian/ /ai-mogai/ /topics/
//           翻页 /ai-duanju/{page}/                     每页 27 条（latest 分区）
//   榜单    /ranks/hot/
//   搜索    /search/video/{kw}/                       翻页 /search/video/{kw}/{page}/
//           结果在 .hg-search-results 里，页面别处的卡片是「猜你喜欢」推荐位
//   详情    /video/{id}/                              第 N 集 /video/{id}/ep-{n}/
//   分集    详情页内联 <script id="videoInitialData">{...}</script>
//           tracking.total_episode / trackingEpisodes{ "1": {video_id, drama_duration} } 有全部分集
//   播放    GET /api/videos/{id}/play?ep={n}&page_texts=0
//           -> data.video_url 就是 m3u8 直链（带 auth_key，有时效，必须现取）
//           m3u8 内是 AES-128 加密分片，key 在 mts.hhjd.mobi，播放器/App 侧处理，模块不用解密。
//
// 字段铁律：时长叫 durationText；集数挂 totalEpisode；tags / onlineDate 挂在 drama 里。
// 站点没有演员/作者主页，author 是空串的不硬造。

var SITE = 'https://51djweb.com';
var UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
var CHANNEL = '51短剧';
var PAGE_SIZE = 27;
var MEDIA_TTL = 20 * 60 * 1000;

var CATEGORIES = [
  { id: 'ai-duanju', name: 'AI成人短剧', path: '/ai-duanju/' },
  { id: 'yuanchuang', name: '51原创', path: '/51-yuanchuang/' },
  { id: 'ai-manju', name: 'AI漫剧', path: '/ai-manju/' },
  { id: 'ai-huanlian', name: 'AI换脸', path: '/ai-huanlian/' },
  { id: 'ai-mogai', name: 'AI魔改', path: '/ai-mogai/' },
  { id: 'topics', name: '专题', path: '/topics/' },
  { id: 'hot', name: '热播榜', path: '/ranks/hot/' },
  // 首页「热门标签」18 个（2026-12-05 抓首页 .hg-home-popular-tags 实测）。
  // 标签页每页 27 条，翻页是 /tag/{slug}/page/{n}/（不是 /tag/{slug}/{n}/，后者 404）。
  { id: 'tag-doushi', name: '都市', path: '/tag/doushi/', tag: true },
  { id: 'tag-gufeng', name: '古风', path: '/tag/gufeng/', tag: true },
  { id: 'tag-qihuan', name: '奇幻', path: '/tag/qihuan/', tag: true },
  { id: 'tag-xiandai', name: '现代', path: '/tag/xiandai/', tag: true },
  { id: 'tag-zhichang', name: '职场', path: '/tag/zhichang/', tag: true },
  { id: 'tag-nixi', name: '逆袭', path: '/tag/nixi/', tag: true },
  { id: 'tag-xiaoyuan', name: '校园', path: '/tag/xiaoyuan/', tag: true },
  { id: 'tag-lvmao', name: '绿帽', path: '/tag/lvmao/', tag: true },
  { id: 'tag-shunv', name: '熟女', path: '/tag/shunv/', tag: true },
  { id: 'tag-muzi', name: '母子', path: '/tag/muzi/', tag: true },
  { id: 'tag-luanlun', name: '乱伦', path: '/tag/luanlun/', tag: true },
  { id: 'tag-xitong', name: '系统', path: '/tag/xitong/', tag: true },
  { id: 'tag-xianxia', name: '仙侠', path: '/tag/xianxia/', tag: true },
  { id: 'tag-hougong', name: '后宫', path: '/tag/hougong/', tag: true },
  { id: 'tag-dananzhu', name: '大男主', path: '/tag/dananzhu/', tag: true },
  { id: 'tag-xingzhuan', name: '性转', path: '/tag/xingzhuan/', tag: true },
  { id: 'tag-naodong', name: '脑洞', path: '/tag/naodong/', tag: true },
  { id: 'tag-yujie', name: '御姐', path: '/tag/yujie/', tag: true }
];

function clean(s) {
  return String(s == null ? '' : s)
    .replace(/<[^>]*>/g, ' ')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ')
    .replace(/&#x27;/g, "'").replace(/&mdash;/g, '—')
    .replace(/\u3000/g, ' ').replace(/\s+/g, ' ')
    .trim();
}

function absUrl(raw) {
  var v = String(raw == null ? '' : raw).trim();
  if (!v) return '';
  if (v.indexOf('//') === 0) return 'https:' + v;
  if (/^https?:\/\//i.test(v)) return v;
  return SITE + (v.charAt(0) === '/' ? v : '/' + v);
}

function get(path, referer) {
  var url = /^https?:\/\//i.test(String(path)) ? String(path) : SITE + String(path);
  var headers = {
    'User-Agent': UA,
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
    'Sec-Fetch-Dest': 'document',
    'Sec-Fetch-Mode': 'navigate',
    'Sec-Fetch-Site': 'none',
    'Sec-Fetch-User': '?1',
    'Upgrade-Insecure-Requests': '1',
    'Referer': referer || (SITE + '/')
  };
  var last = '';
  for (var i = 0; i < 3; i++) {
    var res = null;
    try {
      res = host.fetch({ method: 'GET', url: url, headers: headers, followRedirects: true });
    } catch (e) {
      last = e && e.message ? e.message : '请求异常';
      continue;
    }
    if (res && res.status >= 200 && res.status < 300) {
      var body = res.body || '';
      if (body && String(body).length > 500) return String(body);
      last = '空正文';
    } else {
      last = 'HTTP ' + (res ? res.status : '?');
    }
  }
  throw new Error('51短剧请求失败（' + last + '）');
}

function getJson(path, referer) {
  var url = /^https?:\/\//i.test(String(path)) ? String(path) : SITE + String(path);
  var headers = {
    'User-Agent': UA,
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    'Referer': referer || (SITE + '/'),
    'X-Requested-With': 'XMLHttpRequest'
  };
  var res = host.fetch({ method: 'GET', url: url, headers: headers, followRedirects: true });
  if (!res || res.status < 200 || res.status >= 300) {
    throw new Error('51短剧接口失败（HTTP ' + (res ? res.status : '?') + '）');
  }
  var raw = res.body || '';
  var json = JSON.parse(String(raw));
  if (!json || json.status !== 1) {
    throw new Error('51短剧接口返回失败');
  }
  return json.data || {};
}

// 卡片（分类/搜索通用）：
// <div class="hg-drama-card" data-track-id="14813" data-track-title="...">
//   <a class="hg-drama-card__cover-link" href="/video/14813/"><img data-src="封面">
//   <span class="hg-drama-card__episode" data-ep-base="更新至9集">...</span>
//   <h3 class="hg-drama-card__title"><a href="/video/14813/">标题</a></h3>
//   <p class="hg-drama-card__desc">简介</p>
//   <div class="hg-drama-card__tags"><a class="hg-tag">标签</a></div>
function parseCards(html, scoped) {
  var src = String(html || '');
  // 搜索页要只取真实结果区，别把「猜你喜欢」推荐位算进去
  if (scoped === 'search') {
    var start = src.indexOf('class="hg-search-results"');
    if (start >= 0) src = src.slice(start);
  }
  // 分类页有 latest/hot/original/random 多个分区，每区 27 条。
  // 只取默认 latest 分区，否则一页会混成 70+ 条、hasMore 永远为真。
  if (scoped === 'category') {
    var s = src.indexOf('data-channel-panel="latest"');
    if (s >= 0) {
      var next = src.indexOf('data-channel-panel="hot"', s);
      src = src.slice(s, next > s ? next : s + 90000);
    }
  }
  // 标签页：真实列表在 <div class="hg-card-grid is-active">，
  // 页面侧栏/推荐位也有 hg-drama-card，只取这个 grid 到 </section> 之间。
  if (scoped === 'tag') {
    var g = src.indexOf('class="hg-card-grid');
    if (g >= 0) {
      var end = src.indexOf('</section>', g);
      src = src.slice(g, end > g ? end : g + 90000);
    }
  }
  var out = [];
  var seen = {};
  var parts = src.split(/<div class="hg-drama-card"[^>]*>/);
  for (var i = 1; i < parts.length; i++) {
    var seg = parts[i].slice(0, 3200);
    var href = seg.match(/href="\/video\/(\d+)\/"/);
    if (!href) continue;
    var id = href[1];
    if (seen[id]) continue;

    var title = '';
    var tBlock = seg.match(/class="hg-drama-card__title"[^>]*>([\s\S]*?)<\/h3>/);
    if (tBlock) {
      var ta = tBlock[1].match(/<a[^>]*>([\s\S]*?)<\/a>/);
      // 标题里有给读屏用的 <span class="sr-only">全集在线观看</span>，先摘掉
      var titleHtml = String(ta ? ta[1] : tBlock[1]).replace(/<span[^>]*class="sr-only"[^>]*>[\s\S]*?<\/span>/g, '');
      title = clean(titleHtml);
    }
    if (!title) {
      var alt = seg.match(/<img[^>]+alt="([^"]+)"/);
      title = alt ? clean(alt[1]) : '';
    }
    if (!title) continue;
    seen[id] = 1;

    var cov = seg.match(/<img[^>]+data-src="([^"]+)"/) || seg.match(/<img[^>]+src="([^"]+)"/);
    var cover = cov ? absUrl(cov[1]) : '';
    // 占位图不能当封面
    if (/cover-placeholder/i.test(cover)) cover = '';

    var descBlock = seg.match(/class="hg-drama-card__desc"[^>]*>([\s\S]*?)<\/p>/);
    var desc = descBlock ? clean(descBlock[1]) : '';

    // 角标："更新至9集" / "全60集" / "新上架"
    var epBlock = seg.match(/class="hg-drama-card__episode"[^>]*data-ep-base="([^"]*)"/) ||
                  seg.match(/class="hg-drama-card__episode"[^>]*>([\s\S]*?)<\/span>/);
    var epText = epBlock ? clean(epBlock[1]) : '';
    var epMatch = epText.match(/(?:更新至|全)\s*(\d+)\s*集/);
    var episodeCount = epMatch ? parseInt(epMatch[1], 10) : 0;

    var tags = [];
    var tagBlock = seg.match(/class="hg-drama-card__tags"[^>]*>([\s\S]*?)<\/div>/);
    if (tagBlock) {
      var re = /<a[^>]*class="hg-tag"[^>]*>([\s\S]*?)<\/a>/g;
      var m;
      while ((m = re.exec(tagBlock[1])) !== null) {
        // 标签里有给读屏用的「题材短剧 · 《标题》」，只保留标签本身
        var tagHtml = String(m[1]).replace(/<span[^>]*class="sr-only"[^>]*>[\s\S]*?<\/span>/g, '');
        var t = clean(tagHtml);
        if (t && tags.indexOf(t) < 0 && tags.length < 8) tags.push(t);
      }
    }

    out.push({
      sourceId: id,
      title: title,
      cover: cover,
      desc: desc,
      tags: tags,
      totalEpisode: episodeCount,
      remark: epText
    });
  }
  return out;
}

function toDrama(item) {
  var ep = parseInt(item.totalEpisode, 10);
  var d = {
    id: host.dramaId(item.sourceId),
    source: host.source,
    sourceId: item.sourceId,
    title: item.title,
    name: item.title,
    cover: item.cover || '',
    totalEpisode: ep > 0 ? ep : 1
  };
  if (item.desc) {
    d.desc = item.desc;
    d.intro = item.desc;
  }
  if (item.tags && item.tags.length) d.tags = item.tags.slice(0, 8);
  if (item.remark) d.remark = item.remark;
  return d;
}

function categoryMeta(category) {
  return CATEGORIES.filter(function (c) { return c.id === String(category || 'ai-duanju'); })[0] || CATEGORIES[0];
}

function listPath(category, page) {
  var p = Number(page || 1) < 1 ? 1 : Number(page || 1);
  var meta = categoryMeta(category);
  var base = meta.path;
  if (p <= 1) return base;
  // 标签页翻页是 /tag/{slug}/page/{n}/；分类是 /ai-duanju/{n}/
  if (meta.tag) return base + 'page/' + p + '/';
  return base + p + '/';
}

function searchPath(query, page) {
  var p = Number(page || 1) < 1 ? 1 : Number(page || 1);
  var base = '/search/video/' + encodeURIComponent(query) + '/';
  return p > 1 ? base + p + '/' : base;
}

// 详情页内联 JSON
function initialData(html) {
  var m = String(html || '').match(/<script[^>]*id="videoInitialData"[^>]*>([\s\S]*?)<\/script>/);
  if (!m) return null;
  try { return JSON.parse(m[1]); } catch (e) { return null; }
}

// 51原创 / AI换脸 / AI魔改 这几类详情页没有 tracking / trackingEpisodes，
// 集数只写在 <body data-history="{...}"> 的 JSON 里（HTML 实体编码）：
//   "episode":"更新至3集","total":"3"
// 不读这里会误判「暂无可播放分集」。
function historyData(html) {
  var m = String(html || '').match(/data-history="([\s\S]*?)"/);
  if (!m) return {};
  var raw = String(m[1])
    .replace(/&#34;/g, '"').replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'").replace(/&apos;/g, "'")
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
  try { return JSON.parse(raw) || {}; } catch (e) { return {}; }
}

// JSON-LD 里的 VideoObject（时长、上传时间、题材）
function videoObject(html) {
  var blocks = String(html || '').match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g) || [];
  for (var i = 0; i < blocks.length; i++) {
    var raw = blocks[i].replace(/^<script[^>]*>/, '').replace(/<\/script>$/, '');
    try {
      var obj = JSON.parse(raw);
      var graph = obj && obj['@graph'];
      if (!graph) continue;
      for (var j = 0; j < graph.length; j++) {
        if (graph[j] && graph[j]['@type'] === 'VideoObject') return graph[j];
      }
    } catch (e) { /* 跳过坏块 */ }
  }
  return null;
}

// "PT7M21S" -> "7:21"
function isoDuration(text) {
  var m = String(text || '').match(/^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/);
  if (!m) return '';
  var h = parseInt(m[1] || '0', 10);
  var min = parseInt(m[2] || '0', 10);
  var sec = parseInt(m[3] || '0', 10);
  if (h > 0) return h + ':' + (min < 10 ? '0' + min : min) + ':' + (sec < 10 ? '0' + sec : sec);
  return min + ':' + (sec < 10 ? '0' + sec : sec);
}

module.exports = {
  validCategory: function (category) {
    var id = String(category == null ? '' : category);
    return id === '' || id === 'new' || CATEGORIES.some(function (c) { return c.id === id; });
  },

  categories: function () {
    return CATEGORIES.map(function (c) { return { id: c.id, name: c.name }; });
  },

  catalogPage: function (page, category) {
    var cat = !category || category === 'new' ? 'ai-duanju' : String(category);
    if (!this.validCategory(cat)) throw new Error('没有分类 ' + cat);
    var meta = categoryMeta(cat);
    var raw = parseCards(get(listPath(cat, page)), meta.tag ? 'tag' : 'category');
    return { items: raw.map(toDrama), hasMore: raw.length >= PAGE_SIZE };
  },

  search: function (page, query) {
    var kw = String(query || '').replace(/\s+/g, ' ').trim();
    if (!kw) return { items: [], hasMore: false };
    if (kw.length > 40) throw new Error('搜索关键词过长');
    var raw = parseCards(get(searchPath(kw, page)), 'search');
    return { items: raw.map(toDrama), hasMore: raw.length >= 10 };
  },

  detail: function (sourceId) {
    var id = String(sourceId || '').trim();
    if (!/^\d{1,12}$/.test(id)) throw new Error('51短剧剧集标识无效');
    var path = '/video/' + id + '/';
    var html = get(path);
    var data = initialData(html) || {};
    var vo = videoObject(html) || {};
    var tracking = data.tracking || {};

    var title = clean(data.title || '');
    if (!title) {
      var h1 = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
      title = h1 ? clean(h1[1]) : '';
    }
    if (!title) throw new Error('51短剧详情缺少剧集名称');

    var cover = clean(data.coverSrc || '');
    if (!cover && vo.thumbnailUrl && vo.thumbnailUrl.length) cover = vo.thumbnailUrl[0];
    if (/cover-placeholder/i.test(cover)) cover = '';

    var desc = clean(data.description || vo.description || '');
    var tags = [];
    if (data.tags && data.tags.length) {
      for (var i = 0; i < data.tags.length && tags.length < 12; i++) {
        var t = clean(data.tags[i]);
        if (t && tags.indexOf(t) < 0) tags.push(t);
      }
    }
    if (!tags.length && vo.genre && vo.genre.length) {
      for (var j = 0; j < vo.genre.length && tags.length < 12; j++) {
        var g = clean(vo.genre[j]);
        if (g && tags.indexOf(g) < 0) tags.push(g);
      }
    }

    // 集数优先级：
    //   tracking.total_episode（AI成人短剧/漫剧/专题有）
    //   → body data-history 的 total（51原创/AI换脸/AI魔改只有这个）
    //   → trackingEpisodes 键数
    //   → epPlaySrcs 键数（只预置当前集和邻集，不可靠，最后才用）
    var history = historyData(html);
    var total = parseInt(tracking.total_episode || 0, 10);
    if (!total) total = parseInt(history.total || 0, 10);
    var episodeMap = data.trackingEpisodes || {};
    var epKeys = Object.keys(episodeMap);
    if (!total || total < epKeys.length) total = epKeys.length;
    if (!total) {
      var srcMap = data.epPlaySrcs || {};
      total = Object.keys(srcMap).length;
    }
    if (!total) total = 1;

    var durationText = isoDuration(vo.duration || '');
    if (!durationText && data.episodeDurationLabels) {
      durationText = clean(data.episodeDurationLabels['1'] || '');
    }

    var onlineDate = clean(vo.uploadDate || data.time || '');
    if (onlineDate) onlineDate = onlineDate.replace('T', ' ').replace(/\+.*$/, '').trim();

    var drama = {
      id: host.dramaId(id),
      source: host.source,
      sourceId: id,
      title: title,
      name: title,
      cover: cover,
      desc: desc,
      intro: desc,
      channelName: CHANNEL,
      totalEpisode: total,
      remark: '全' + total + '集'
    };
    if (tags.length) drama.tags = tags;
    if (durationText) drama.durationText = durationText;
    if (onlineDate) drama.onlineDate = onlineDate;
    var author = clean(data.author || '');
    if (author) drama.author = author;

    var chapters = [];
    for (var k = 1; k <= total; k++) {
      var label = data.episodeDurationLabels && data.episodeDurationLabels[String(k)];
      chapters.push({
        id: host.chapterId(id, 'ep-' + k),
        source: host.source,
        title: '第' + k + '集',
        currentEpisode: k,
        videoUrl: 'djweb51-play://' + id + '/' + k,
        pageUrl: SITE + path,
        referer: SITE + '/',
        durationText: label ? clean(label) : ''
      });
    }

    try {
      host.cacheSet('eps:' + id, JSON.stringify(chapters), MEDIA_TTL);
    } catch (e) { /* 忽略 */ }

    return { drama: drama, chapters: chapters };
  },

  resolveMedia: function (task) {
    var t = task || {};
    var chapter = t.chapter || {};
    var parts = String(chapter.id || '').split(':');
    var sourceId = parts.length >= 3 && parts[0] === host.source ? parts[1] : '';
    var episode = 0;
    if (parts.length >= 3) {
      var tail = parts[2] || '';
      var em = String(tail).match(/(\d+)$/);
      if (em) episode = parseInt(em[1], 10);
    }
    if (!/^\d{1,12}$/.test(sourceId)) {
      var rest = String(t.dramaId || '').replace(new RegExp('^' + host.source + ':'), '');
      sourceId = rest.split(':')[0];
    }
    if (!/^\d{1,12}$/.test(sourceId)) throw new Error('51短剧播放信息无效，请刷新详情');
    if (!episode || episode < 1) episode = 1;

    var pageUrl = SITE + '/video/' + sourceId + '/';
    var data = null;
    try {
      data = getJson('/api/videos/' + sourceId + '/play?ep=' + episode + '&page_texts=0', pageUrl);
    } catch (e) {
      data = null;
    }
    if (!data || !data.video_url) {
      // token 失效/接口抖动时重试一次
      data = getJson('/api/videos/' + sourceId + '/play?ep=' + episode + '&page_texts=0', pageUrl);
    }
    var url = data && data.video_url ? String(data.video_url).trim() : '';
    if (!/^https?:\/\//i.test(url)) throw new Error('51短剧该集暂无可播放地址');

    var media = {
      url: url,
      referer: pageUrl,
      quality: 1080,
      credentials: { origin: SITE, referer: pageUrl, userAgent: UA }
    };
    try {
      return host.prepareWebMedia(media, CHANNEL);
    } catch (e) {
      return media;
    }
  }
};
