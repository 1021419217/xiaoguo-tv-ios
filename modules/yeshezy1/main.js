// 夜社资源（yeshezy1.com）站源模块 · 小果影视 模块 API 1
//
// 站点是 MacCMS + panghu 模板（无 JSON-LD）：
//   首页  /                                  混合最新（含写真/小说，不适合播放器，仅作兜底）
//   分类  /vodtype/{id}.html                 翻页 /vodtype/{id}-{page}.html（每页 30 条）
//   搜索  /vodsearch/-------------.html?wd={kw}
//         翻页 /vodsearch/-------------{page}---.html?wd={kw}（每页 20 条）
//   详情  /voddetail/{id}.html
//   播放  m3u8 直链已内联在详情页的 <div class="videolist"> 里：
//         onclick="setCopyData('https://.../play.m3u8')" 第N集$URL
//         不需要再请求 /vodplay/ 页面；播放时重抓详情页可避开链接过期。
//
// 只纳入有 m3u8 的分类：视频、有声、影视。写真是 JPG 列表、漫画是图片章节，
// 小说是文本，App 无法播放，故不进分类。
//
// 模块函数必须同步。

var SITE = 'https://yeshezy1.com';
var UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
var CHANNEL = '夜社资源';
var PAGE_SIZE = 30;
// 搜索页每页 10 条（页面里另外 10 个详情链接是推荐位，不是搜索结果）
var SEARCH_SIZE = 10;
var MEDIA_TTL = 30 * 60 * 1000;

var CATEGORIES = [
  { id: 'video', name: '视频', path: '/vodtype/1.html' },
  { id: 'aiju', name: 'AI短剧', path: '/vodtype/28.html' },
  { id: 'duanju', name: '擦边短剧', path: '/vodtype/10.html' },
  { id: 'guochan', name: '国产视频', path: '/vodtype/6.html' },
  { id: 'jav', name: '日本AV', path: '/vodtype/7.html' },
  { id: 'west', name: '欧美情色', path: '/vodtype/9.html' },
  { id: 'bj', name: '韩国BJ', path: '/vodtype/43.html' },
  { id: 'anime', name: 'H动漫', path: '/vodtype/8.html' },
  { id: 'audio', name: '有声', path: '/vodtype/2.html' },
  { id: 'novelvoice', name: '有声小说', path: '/vodtype/11.html' },
  { id: 'song', name: '淫词艳曲', path: '/vodtype/12.html' },
  { id: 'talk', name: '激情骚麦', path: '/vodtype/13.html' },
  { id: 'film', name: '影视', path: '/vodtype/45.html' },
  { id: 'movie', name: '精彩电影', path: '/vodtype/46.html' },
  { id: 'tv', name: '热门网剧', path: '/vodtype/47.html' },
  { id: 'variety', name: '热门综艺', path: '/vodtype/48.html' },
  { id: 'cartoon', name: '热血动漫', path: '/vodtype/49.html' },
  { id: 'shortdrama', name: '精彩短剧', path: '/vodtype/50.html' },
  { id: 'review', name: '电影解说', path: '/vodtype/53.html' },
  { id: 'hongguo', name: '红果短剧', path: '/vodtype/51.html' },
  { id: 'oversea', name: '海外短剧', path: '/vodtype/52.html' }
];

function clean(s) {
  return String(s == null ? '' : s)
    .replace(/<[^>]*>/g, ' ')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ')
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
  throw new Error('夜社资源请求失败（' + last + '）');
}

// 卡片：
// <div class="list"><a href="/voddetail/436997.html" title="标题" class="pic">
//   <img src="https://…/cover.jpg"><span class="type">日本AV</span><span class="time">02:04:28</span></a>
//   <a href="/voddetail/436997.html" title="标题" class="info"><div class="title">标题</div>
//   <div class="time"><i class="icon calendar-fill"></i> 2026-11-24 09:11:38</div></a></div>
function parseCards(html) {
  var out = [];
  var seen = {};
  var parts = String(html || '').split(/<div class="list">/);
  for (var i = 1; i < parts.length; i++) {
    var seg = parts[i].slice(0, 2200);
    var href = seg.match(/href="\/voddetail\/(\d+)\.html"/);
    if (!href) continue;
    var id = href[1];
    if (seen[id]) continue;
    var tAttr = seg.match(/title="([^"]+)"/);
    var tDiv = seg.match(/<div class="title">([\s\S]*?)<\/div>/);
    var title = clean(tAttr ? tAttr[1] : (tDiv ? tDiv[1] : ''));
    if (!title) continue;
    seen[id] = 1;
    var cov = seg.match(/<img[^>]+src="([^"]+)"/);
    var dur = seg.match(/<span class="time">([^<]*)<\/span>/);
    var date = seg.match(/<div class="time">[\s\S]*?<\/i>\s*([^<]+)<\/div>/);
    // 列表角标两种含义：短剧是「共5集」，AV 是「02:04:28」。
    // durationText 只认时间格式；集数角标必须解析成 totalEpisode，
    // 否则列表卡片会显示「1集」（App 只读 totalEpisode，不读 remark）。
    var badge = dur ? clean(dur[1]) : '';
    var duration = /^\d{1,2}:\d{2}(?::\d{2})?$/.test(badge) ? badge : '';
    var epMatch = badge.match(/^共\s*(\d+)\s*集$/);
    var episodeCount = epMatch ? parseInt(epMatch[1], 10) : 0;
    out.push({
      sourceId: id,
      title: title,
      cover: cov ? absUrl(cov[1]) : '',
      durationText: duration,
      onlineDate: date ? clean(date[1]) : '',
      totalEpisode: episodeCount,
      remark: !duration && badge ? badge : ''
    });
  }
  return out;
}

// 搜索页是另一套卡片（不是列表页的 div.list）：
// <div class="search"><div class="row cf">
//   <a href="/voddetail/{id}.html" class="blocka"><img src="封面"><span class="type">视频</span></a>
//   <h3 class="title"><a href="..." title="标题">标题</a></h3>
//   <p><span><i ...></i>时长：</span>30:56</p><p><span>更新：</span>2026-12-02 01:12:26</p>
// 搜索会混入写真/漫画/小说（图片和文本，App 播不了），按大类标签过滤。
function parseSearchCards(html) {
  var out = [];
  var seen = {};
  var raw = String(html || '');
  var parts = raw.split(/<div class="search">/);
  for (var i = 1; i < parts.length; i++) {
    var seg = parts[i].slice(0, 2600);
    var href = seg.match(/href="\/voddetail\/(\d+)\.html"/);
    if (!href) continue;
    var id = href[1];
    if (seen[id]) continue;
    seen[id] = 1;
    var type = (seg.match(/<span class="type">([^<]*)<\/span>/) || [])[1] || '';
    type = clean(type);
    var tAttr = seg.match(/<a[^>]+title="([^"]+)"/);
    var title = clean(tAttr ? tAttr[1] : '');
    if (!title) continue;
    var cov = seg.match(/<img[^>]+src="([^"]+)"/);
    var dur = seg.match(/时长：<\/span>([^<]+)/);
    var date = seg.match(/更新：<\/span>([^<]+)/);
    out.push({
      sourceId: id,
      title: title,
      cover: cov ? absUrl(cov[1]) : '',
      durationText: dur && /^\d{1,2}:\d{2}(?::\d{2})?$/.test(clean(dur[1])) ? clean(dur[1]) : '',
      onlineDate: date ? clean(date[1]) : '',
      mediaType: type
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
    // 多集短剧从角标「共N集」拿到真实集数；拿不到才回退 1。
    // 写死 1 会让列表卡片永远显示「1集」（App 只读 totalEpisode，不读 remark）。
    totalEpisode: ep > 1 ? ep : 1
  };
  if (item.durationText) d.durationText = item.durationText;
  if (item.onlineDate) d.onlineDate = item.onlineDate;
  if (item.remark) d.remark = item.remark;
  return d;
}

function listPath(category, page) {
  var p = Number(page || 1) < 1 ? 1 : Number(page || 1);
  var meta = CATEGORIES.filter(function (c) { return c.id === String(category || 'video'); })[0] || CATEGORIES[0];
  return meta.path.replace(/\.html$/, '') + (p > 1 ? '-' + p : '') + '.html';
}

function searchPath(query, page) {
  var p = Number(page || 1) < 1 ? 1 : Number(page || 1);
  var slug = p > 1 ? '-------------' + p + '---' : '-------------';
  return '/vodsearch/' + slug + '.html?wd=' + encodeURIComponent(query);
}

// 详情页的 m3u8：onclick="setCopyData('URL')" class="link">第N集$URL</a>
function parseVideos(html) {
  var out = [];
  var seen = {};
  var start = String(html || '').indexOf('<div class="videolist">');
  if (start < 0) return out;
  var end = String(html).indexOf('detailhot', start);
  var seg = String(html).slice(start, end > start ? end : start + 20000);
  var re = /setCopyData\('([^']+)'\)[^>]*class="link">([\s\S]{0,120}?)<\/a>/g;
  var m;
  while ((m = re.exec(seg)) !== null) {
    var url = m[1].trim();
    if (!/\.m3u8(?:\?|$)/i.test(url) || seen[url]) continue;
    seen[url] = 1;
    var label = clean(String(m[2] || '').split('$')[0]) || ('第' + (out.length + 1) + '集');
    out.push({ title: label, url: url });
  }
  return out;
}

// 详情页信息区：<p><span><i ...></i>时长：</span>23:16</p>
function parseInfo(html) {
  var info = {};
  var links = {};
  var start = String(html || '').indexOf('<div class="detailinfo');
  var seg = start >= 0 ? String(html).slice(start, start + 5000) : String(html || '');
  var re = /<p>\s*<span>(?:<i[^>]*><\/i>)?([^<：:]+)[：:]\s*<\/span>([\s\S]*?)<\/p>/g;
  var m;
  while ((m = re.exec(seg)) !== null) {
    var key = clean(m[1]);
    info[key] = clean(m[2]);
    var names = [];
    var lr = /<a[^>]*>([\s\S]*?)<\/a>/g;
    var a;
    while ((a = lr.exec(m[2])) !== null) {
      var name = clean(a[1]);
      if (name) names.push(name);
    }
    links[key] = names;
  }
  return { info: info, links: links, segment: seg };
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
    var cat = !category || category === 'new' ? 'video' : String(category);
    if (!this.validCategory(cat)) throw new Error('没有分类 ' + cat);
    var raw = parseCards(get(listPath(cat, page)));
    return { items: raw.map(toDrama), hasMore: raw.length >= PAGE_SIZE };
  },

  search: function (page, query) {
    var kw = String(query || '').replace(/\s+/g, ' ').trim();
    if (!kw) return { items: [], hasMore: false };
    if (kw.length > 40) throw new Error('搜索关键词过长');
    var raw = parseSearchCards(get(searchPath(kw, page)));
    var playable = raw.filter(function (it) {
      return !it.mediaType || it.mediaType === '视频' || it.mediaType === '有声' || it.mediaType === '影视';
    });
    return { items: playable.map(toDrama), hasMore: raw.length >= SEARCH_SIZE };
  },

  detail: function (sourceId) {
    var id = String(sourceId || '').trim();
    if (!/^\d{1,12}$/.test(id)) throw new Error('夜社资源剧集标识无效');
    var path = '/voddetail/' + id + '.html';
    var html = get(path);
    var parsed = parseInfo(html);
    var info = parsed.info;
    var links = parsed.links;

    var h1 = html.match(/<div class="detailinfo[^"]*">[\s\S]*?<h1[^>]*>([\s\S]*?)<\/h1>/) ||
             html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
    var title = h1 ? clean(h1[1]) : '';
    if (!title) throw new Error('夜社资源详情缺少剧集名称');
    var cov = html.match(/<div class="detailpic[^"]*">[\s\S]*?<img[^>]+src="([^"]+)"/);
    var desc = html.match(/<div class="tjuqing">([\s\S]*?)<\/div>/);
    var tagBlock = html.match(/<div class="tags">([\s\S]*?)<\/div>/);

    var videos = parseVideos(html);
    if (!videos.length) throw new Error('夜社资源该剧暂无可播放分集');
    try { host.cacheSet('videos:' + id, JSON.stringify(videos), MEDIA_TTL); } catch (e) { /* 忽略 */ }

    var drama = {
      id: host.dramaId(id),
      source: host.source,
      sourceId: id,
      title: title,
      name: title,
      cover: cov ? absUrl(cov[1]) : '',
      desc: desc ? clean(desc[1]) : '',
      intro: desc ? clean(desc[1]) : '',
      channelName: CHANNEL,
      totalEpisode: videos.length,
      remark: '全' + videos.length + '集'
    };

    // 站点没有独立的演员/片商主页，「类型」是厂牌/系列标签，只填名字不造 ID。
    var makerNames = links['类型'] || [];
    if (makerNames.length) drama.maker = makerNames[0];
    // 有声站的 CV 是朗读者，属于本条目真实演员信息，挂进 drama.actors。
    var cvNames = links['CV'] || [];
    if (cvNames.length) drama.actors = cvNames.slice(0, 16);
    if (info['时长']) drama.durationText = info['时长'];
    if (info['更新']) drama.onlineDate = info['更新'];
    var tags = [];
    if (tagBlock) {
      var tr = /<a[^>]*>([\s\S]*?)<\/a>/g;
      var tm;
      while ((tm = tr.exec(tagBlock[1])) !== null) {
        var t = clean(tm[1]);
        if (t && tags.indexOf(t) < 0 && tags.length < 12) tags.push(t);
      }
    }
    if (tags.length) drama.tags = tags;

    var chapters = [];
    for (var i = 0; i < videos.length; i++) {
      chapters.push({
        id: host.chapterId(id, String(i + 1)),
        source: host.source,
        title: videos[i].title,
        currentEpisode: i + 1,
        videoUrl: 'yeshezy1-play://' + id + '/' + (i + 1),
        pageUrl: SITE + path,
        referer: SITE + '/'
      });
    }
    return { drama: drama, chapters: chapters };
  },

  resolveMedia: function (task) {
    var t = task || {};
    var chapter = t.chapter || {};
    var parts = String(chapter.id || '').split(':');
    var sourceId = parts.length >= 3 && parts[0] === host.source ? parts[1] : '';
    var episode = parts.length >= 3 ? parseInt(parts[2], 10) : 0;
    if (!/^\d{1,12}$/.test(sourceId)) {
      var rest = String(t.dramaId || '').replace(new RegExp('^' + host.source + ':'), '');
      sourceId = rest.split(':')[0];
    }
    if (!/^\d{1,12}$/.test(sourceId)) throw new Error('夜社资源播放信息无效，请刷新详情');
    if (!episode || episode < 1) episode = 1;

    var videos = null;
    try {
      var cached = host.cacheGet('videos:' + sourceId);
      if (cached) videos = JSON.parse(cached);
    } catch (e) { videos = null; }
    if (!videos || !videos.length) videos = parseVideos(get('/voddetail/' + sourceId + '.html'));
    if (!videos.length) throw new Error('夜社资源该剧暂无可播放地址');
    var idx = Math.max(0, Math.min(videos.length - 1, episode - 1));
    var pageUrl = SITE + '/voddetail/' + sourceId + '.html';
    var media = host.prepareWebMedia({ url: videos[idx].url, referer: pageUrl, quality: 1080 }, CHANNEL);
    media.referer = pageUrl;
    return media;
  }
};
