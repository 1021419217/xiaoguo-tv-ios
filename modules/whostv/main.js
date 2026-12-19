// whos.tv（bad.news 的新站）—— 服务端渲染，直接 HTTP 可访问，不需要站点验证。
//
// ⚠️ 模块 id 是 whostv，但**真实域名是 whos.tv**。
//    不存在 whostv.com 这个站（有人拿它去测过，得到空响应后误判"站点已废"）。
//    改动前请以 manifest.json 的 baseUrl 为准，不要按模块 id 拼域名。
//   列表  /videos、/videos/page-{n}（每页 12 条），排行榜 /ranking/video
//   卡片  <a href="/videos/{code}"> … <div data-cover-src="{hex}"> … <h3>标题</h3>
//   封面  data-cover-src 是「hex(明文逐字节 XOR 密钥) + 2 位十六进制密钥」
//   详情  /videos/{code}，og:title / og:image，播放地址在 <source src="…m3u8">
//   bad.news 已并入 whos.tv，两者内容一致。

const SITE = 'https://whos.tv';
// 站点在 Cloudflare 后面：只带 iPhone UA 的简单请求会被拦（403 CF 挑战页
// "Just a moment..."，实测 2026-12-19）。必须带完整 Chrome 浏览器指纹：
// UA + sec-ch-ua + Sec-Fetch-* 全套，实测各入口（列表/翻页/排行榜/搜索/详情）稳定 200。
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const BROWSER_HEADERS = {
  'User-Agent': UA,
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
  'sec-ch-ua': '"Chromium";v="131", "Not_A Brand";v="24", "Google Chrome";v="131"',
  'sec-ch-ua-mobile': '?0',
  'sec-ch-ua-platform': '"Windows"',
  'Sec-Fetch-Dest': 'document',
  'Sec-Fetch-Mode': 'navigate',
  'Sec-Fetch-Site': 'none',
  'Sec-Fetch-User': '?1',
  'Upgrade-Insecure-Requests': '1',
};
const PAGE_TTL = 10 * 60 * 1000;

const CATEGORIES = [
  { id: 'latest', name: '最新', path: '/videos', page: '/page-<n>' },
  // 排行榜只有一页 50 条：?page=N 只改 canonical 不改内容、/page-N 是 404。
  // 不设 page，catalogPage 对 page>1 直接返回空，避免无限拉同一页。
  { id: 'ranking', name: '排行榜', path: '/ranking/video' },
];

function decodeEntities(value) {
  return String(value == null ? '' : value)
    .replace(/&#x([0-9a-fA-F]+);/g, function (_m, hex) {
      return String.fromCharCode(parseInt(hex, 16));
    })
    .replace(/&#(\d+);/g, function (_m, dec) {
      return String.fromCharCode(parseInt(dec, 10));
    })
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

// lazy-cover.js 的 coolDecrypt：末两位是密钥，其余按字节异或。
function decodeCover(value) {
  const hex = String(value || '');
  if (hex.length < 6 || hex.length % 2 !== 0) return '';
  const key = parseInt(hex.slice(-2), 16);
  if (isNaN(key)) return '';
  const body = hex.slice(0, -2);
  let out = '';
  for (let index = 0; index < body.length; index += 2) {
    out += String.fromCharCode(parseInt(body.substr(index, 2), 16) ^ key);
  }
  return out.replace(/\u0000+$/, '');
}

function get(path, referer) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  let response = null;
  try {
    response = host.fetch({
      method: 'GET',
      url: url,
      headers: Object.assign({}, BROWSER_HEADERS, { Referer: referer || SITE + '/' }),
      anyStatus: true,
      followRedirects: true,
      timeoutMs: 20000,
    });
  } catch (error) {
    throw new Error('whos.tv 连接失败：' + String((error && error.message) || error));
  }
  const status = response.status || 0;
  if (status === 403 || status === 429) {
    // 注意：不带"验证/人机"字样，避免误触发 App 的「去验证」入口（本站不需要）。
    // 完整 Chrome 指纹下正常不会走到这里；若仍出现，多半是临时限流或 CF 升级，
    // 不要引导用户去验证，也不要谎报一定是频率问题。
    throw new Error('whos.tv 暂时无法访问，请稍后重试（HTTP ' + status + '）');
  }
  if (status < 200 || status >= 300) {
    throw new Error('whos.tv 返回 HTTP ' + status + '（' + path + '）');
  }
  return { text: response.body || '', url: response.url || url };
}

function listPath(category, page) {
  const entry =
    CATEGORIES.filter(function (item) {
      return item.id === category;
    })[0] || CATEGORIES[0];
  if (!page || page <= 1) return entry.path;
  if (!entry.page) return entry.path;
  return entry.path + entry.page.replace('<n>', page);
}

// 从页面分页链接取最大页码：/videos/page-N（列表）、/result/page-N（搜索）。
// 末页靠它判断 hasMore（旧 items.length>=10 在末页 11 条时误判 true，再翻就拿空）。
function maxPageLink(html) {
  const text = String(html || '');
  let max = 0;
  const re = /\/(?:videos|result)\/page-(\d+)/g;
  let matched;
  while ((matched = re.exec(text)) !== null) {
    const n = Number(matched[1]);
    if (n > max) max = n;
  }
  return max;
}

function parseCards(html) {
  const text = String(html || '');
  const out = [];
  const seen = {};
  const re = /<a[^>]*href="\/videos\/([^"?#\/]+)"[^>]*>/g;
  let matched;
  while ((matched = re.exec(text)) !== null) {
    const code = matched[1];
    if (seen[code]) continue;
    const tail = text.slice(matched.index, matched.index + 1500);
    const cover = /data-cover-src="([0-9a-fA-F]+)"/.exec(tail);
    if (!cover) continue;
    seen[code] = 1;

    const heading = /<h3[^>]*>([\s\S]{0,200}?)<\/h3>/.exec(tail);
    const bold = /<p[^>]*class="[^"]*font-bold[^"]*"[^>]*>([\s\S]{0,200}?)<\/p>/.exec(tail);
    const alt = /alt="([^"]{0,200})"/.exec(tail);
    const candidates = [
      heading ? decodeEntities(heading[1]) : '',
      bold ? decodeEntities(bold[1]) : '',
      alt ? decodeEntities(alt[1]) : '',
    ];
    let title = '';
    for (const candidate of candidates) {
      if (candidate === '') continue;
      // 排行榜的 alt 只有番号，当作最后兜底
      if (candidate.toUpperCase() === code.toUpperCase() && title === '') {
        title = candidate;
        continue;
      }
      if (candidate.length > title.length) title = candidate;
    }
    if (title === '') title = code;

    out.push({
      sourceId: code,
      title: title,
      cover: decodeCover(cover[1]),
    });
  }
  return out;
}

function toDrama(item) {
  return {
    id: host.dramaId(item.sourceId),
    source: host.source,
    sourceId: item.sourceId,
    title: item.title,
    name: item.title,
    desc: item.sourceId.toUpperCase(),
    intro: '',
    cover: item.cover,
    totalEpisode: 1,
    episodeCount: 1,
    serial: item.sourceId.toUpperCase(),
  };
}

function detailPath(sourceId) {
  return '/videos/' + encodeURIComponent(String(sourceId || '').trim());
}

function detail(sourceId) {
  const code = String(sourceId || '').trim();
  if (code === '') throw new Error('whos.tv 缺少影片编号');
  const page = get(detailPath(code));
  try {
    host.cacheSet('page:' + code, page.text, PAGE_TTL);
  } catch (_) {}

  const raw = decodeEntities(
    (/<meta[^>]*property="og:title"[^>]*content="([^"]*)"/.exec(page.text) || [])[1] || ''
  );
  // og:title 形如 "hez-936 标题"，去掉前缀编号
  const title = raw.replace(/^[a-zA-Z0-9_-]+\s+/, '').trim() || raw || code;
  const cover =
    (/<meta[^>]*property="og:image"[^>]*content="([^"]*)"/.exec(page.text) || [])[1] || '';

  // 详情页信息区：「时长：</span><span>153 分钟</span>」；片商/发行日期/标签
  // 该站多数为空占位（显示 --），只有时长稳定有值。
  const minutes = /时长：<\/span>\s*<span>\s*(\d{1,4})\s*分钟/.exec(page.text);
  const durationText = minutes ? minutes[1] + ' 分钟' : '';

  const drama = {
      id: host.dramaId(code),
      source: host.source,
      sourceId: code,
      title: title,
      name: title,
      desc: code.toUpperCase(),
      intro: '',
      cover: cover,
      totalEpisode: 1,
      episodeCount: 1,
      serial: code.toUpperCase(),
  };
  if (durationText !== '') drama.durationText = durationText;

  return {
    drama: drama,
    chapters: [
      {
        id: host.chapterId(code, '1'),
        source: host.source,
        title: '正片',
        currentEpisode: 1,
        pageUrl: SITE + detailPath(code),
      },
    ],
  };
}

function sourceIdOf(task) {
  const chapter = task.chapter || {};
  const raw = String(chapter.id || task.dramaId || task.sourceId || '');
  const parts = raw.split(':');
  return (parts.length >= 2 ? parts[1] : raw).trim();
}

function mediaOf(html) {
  const matched =
    /<source[^>]*src="([^"]+)"/.exec(html) ||
    /data-src="([^"]+\.m3u8[^"]*)"/.exec(html) ||
    /"(https?:\/\/[^"]+\.m3u8[^"]*)"/.exec(html);
  if (!matched) {
    const peek = String(html || '').replace(/\s+/g, ' ').slice(0, 200);
    throw new Error('詳情頁沒有解析到播放地址｜' + String(html || '').length + ' 字节｜' + peek);
  }
  return matched[1].replace(/\\\//g, '/');
}

function resolveMedia(task) {
  const code = sourceIdOf(task);
  if (code === '') throw new Error('whos.tv 缺少影片编号');

  let html = '';
  try {
    html = host.cacheGet('page:' + code) || '';
  } catch (_) {}
  if (html === '') {
    html = get(detailPath(code)).text;
    try {
      host.cacheSet('page:' + code, html, PAGE_TTL);
    } catch (_) {}
  }

  const url = mediaOf(html);
  const referer = SITE + '/';
  const credentials = { origin: SITE, referer: referer, userAgent: UA };
  try {
    return host.prepareWebMedia(
      { url: url, referer: referer, quality: 1080, credentials: credentials },
      'whos.tv'
    );
  } catch (_) {
    return { url: url, referer: referer, quality: 1080, credentials: credentials };
  }
}

module.exports = {
  validCategory(category) {
    return (
      !category ||
      CATEGORIES.some(function (entry) {
        return entry.id === category;
      })
    );
  },

  categories() {
    return CATEGORIES.map(function (entry) {
      return { id: entry.id, name: entry.name };
    });
  },

  catalogPage(page, category) {
    const entry =
      CATEGORIES.filter(function (item) {
        return item.id === category;
      })[0] || CATEGORIES[0];
    const target = page && page > 1 ? Number(page) : 1;
    // 没有分页的分类（排行榜只有一页）：page>1 直接返回空，别反复拿同一页。
    if (!entry.page && target > 1) return { items: [], hasMore: false };
    const response = get(listPath(category, target));
    const items = parseCards(response.text).map(toDrama);
    if (items.length === 0) {
      // 越界页返回 0 卡片：给空结果让 App 停止，不抛错（抛错会触发重试/转圈）。
      if (target > 1) return { items: [], hasMore: false };
      const peek = String(response.text || '').replace(/\s+/g, ' ').slice(0, 200);
      throw new Error(
        '列表没有解析到内容｜' + response.text.length + ' 字节｜' + peek
      );
    }
    // 用页面分页链接最大页码判断末页（末页 11 条时旧 items.length>=10 会误判 true）。
    // 排行榜没有分页（entry.page 不存在）：永远 hasMore=false，避免反复拉同一页。
    if (!entry.page) return { items: items, hasMore: false };
    const maxPage = maxPageLink(response.text);
    return { items: items, hasMore: maxPage > 0 ? maxPage > target : items.length >= 10 };
  },

  search(page, query) {
    const keyword = String(query || '').trim();
    if (keyword === '') return { items: [], hasMore: false };
    const current = page && page > 1 ? page : 1;
    // 站点的真实搜索入口是首页表单 action="/result"?search=，参数名 search。
    // 用 /videos?keyword= 会被忽略，返回默认列表（表现为永远同样十几条）。
    const search = '?search=' + encodeURIComponent(keyword);
    const paths =
      current === 1
        ? ['/result' + search]
        : ['/result/page-' + current + search, '/result' + search + '&page=' + current];
    for (const path of paths) {
      const response = get(path);
      const items = parseCards(response.text).map(toDrama);
      if (items.length > 0) {
        const maxPage = maxPageLink(response.text);
        return { items: items, hasMore: maxPage > 0 ? maxPage > current : items.length >= 10 };
      }
    }
    return { items: [], hasMore: false };
  },

  detail: detail,

  resolveMedia: resolveMedia,
};
