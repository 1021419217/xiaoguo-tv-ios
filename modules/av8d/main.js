// AV8D —— 服务端渲染的 HTML 站，列表用 class="video-img-box" 卡片，
// 详情页带 schema.org VideoObject 的 JSON-LD，其中 contentUrl 就是可直接播放的 m3u8。
// 分片托管在 tiktokcdn 上，扩展名伪装成 .image 且带 PNG 头，由本地代理剥离。

const SITE = 'https://av8d.vip';
const UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
const PAGE_TTL = 10 * 60 * 1000;
// 解析出来的 720p/480p 子 playlist 地址不带 token、不依赖 master，
// 实测 30 分钟仍有效。缓存它可让重复点播跳过「抓详情页 + 预拉 master」
// 两步（其中预拉 master 走第三方 CDN，TLS 握手 0.6~1.7 秒，是转圈主因）。
const LEVEL_TTL = 30 * 60 * 1000;

const CATEGORIES = [
  { id: 'latest', name: '最新', path: '/' },
  { id: 'censored', name: '有碼', path: '/lists/censored' },
  { id: 'uncensored', name: '無碼', path: '/lists/uncensored' },
  { id: 'amateur', name: '素人', path: '/lists/amateur' },
  { id: 'fc2', name: 'FC2', path: '/lists/fc2' },
];

function clean(value) {
  return String(value == null ? '' : value)
    .replace(/<[^>]*>/g, '')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function get(path, referer) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  let response = null;
  try {
    response = host.fetch({
      method: 'GET',
      url: url,
      headers: {
        'User-Agent': UA,
        Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
        Referer: referer || SITE + '/',
      },
      anyStatus: true,
      followRedirects: true,
      timeoutMs: 20000,
    });
  } catch (error) {
    throw new Error('AV8D 连接失败：' + String((error && error.message) || error));
  }
  const status = response.status || 0;
  if (status < 200 || status >= 300) {
    throw new Error('AV8D 返回 HTTP ' + status + '（' + path + '）');
  }
  return { text: response.body || '', url: response.url || url };
}

function listPath(category, page) {
  const entry =
    CATEGORIES.filter(function (item) {
      return item.id === category;
    })[0] || CATEGORIES[0];
  if (!page || page <= 1) return entry.path;
  return entry.path + '?page=' + page;
}

// 页面里出现 page={下一頁} 的链接才算还有更多。站点只在分类页输出分页控件，
// 首页没有任何 page= 链接，靠这个能准确判断到底。
function hasNextPage(html, page) {
  return new RegExp('page=' + (Number(page || 1) + 1) + '(?=[^0-9]|$)').test(
    String(html || ''),
  );
}

function parseCards(html) {
  const out = [];
  const seen = {};
  const parts = String(html || '').split('<div class="video-img-box');
  for (let index = 1; index < parts.length; index++) {
    const seg = parts[index].slice(0, 2600);
    const link = /href="https?:\/\/[^"\/]*\/videos\/([^"?#]+)"/.exec(seg);
    if (!link) continue;
    const code = link[1];
    if (code === '' || seen[code]) continue;
    seen[code] = 1;

    let title = '';
    const titled = /<h6 class="title">\s*<a[^>]*>([\s\S]*?)<\/a>/.exec(seg);
    if (titled) title = clean(titled[1]);
    if (title === '') {
      const alt = /<img[^>]*alt="([^"]*)"/.exec(seg);
      title = alt ? clean(alt[1]) : code;
    }

    const cover =
      /<img[^>]*src="([^"]+)"[^>]*data-preview=/.exec(seg) ||
      /<img[^>]*data-preview="([^"]+)"/.exec(seg) ||
      /<img[^>]*src="([^"]+)"/.exec(seg);

    const sub = /<p class="sub-title">([\s\S]*?)<\/p>/.exec(seg);
    const subText = sub ? clean(sub[1]) : '';
    const duration = /(\d{1,2}:\d{2}(?::\d{2})?)/.exec(subText);

    out.push({
      sourceId: code,
      title: title,
      cover: cover ? cover[1] : '',
      duration: duration ? duration[1] : '',
      sub: subText,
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
    durationText: item.duration || '',
    desc: '',
    intro: '',
    cover: item.cover,
    totalEpisode: 1,
    episodeCount: 1,
    remark: item.sourceId,
  };
}

function videoObject(html) {
  const blocks = String(html || '').match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g) || [];
  for (const block of blocks) {
    const body = block.replace(/^<script[^>]*>/, '').replace(/<\/script>$/, '');
    let data = null;
    try {
      data = JSON.parse(body);
    } catch (_) {
      continue;
    }
    if (data && data['@type'] === 'VideoObject') return data;
    if (Array.isArray(data)) {
      for (const entry of data) {
        if (entry && entry['@type'] === 'VideoObject') return entry;
      }
    }
  }
  return null;
}

function decodeTag(href) {
  const raw = String(href || '').split('/tags/')[1] || '';
  try {
    return decodeURIComponent(raw);
  } catch (_) {
    return raw;
  }
}

function detail(sourceId) {
  const code = String(sourceId || '').trim();
  if (code === '') throw new Error('AV8D 缺少影片编号');
  const page = get('/videos/' + encodeURIComponent(code));
  try {
    host.cacheSet('page:' + code, page.text, PAGE_TTL);
  } catch (_) {}

  const meta = videoObject(page.text);
  const title = meta && meta.name ? clean(meta.name) : code;
  const cover = meta && meta.thumbnailUrl ? meta.thumbnailUrl : SITE + '/cover/' + code + '.jpg';
  const actors = [];
  if (meta && Array.isArray(meta.actor)) {
    for (const person of meta.actor) {
      const name = clean((person && person.name) || '');
      if (name !== '') actors.push(name);
    }
  }
  const maker = meta && meta.publisher ? clean(meta.publisher.name || '') : '';

  const tags = [];
  const tagHrefs = page.text.match(/href="[^"]*\/tags\/[^"]+"/g) || [];
  for (const href of tagHrefs) {
    const name = decodeTag(href.replace(/^href="/, '').replace(/"$/, ''));
    if (name !== '' && tags.indexOf(name) < 0 && tags.length < 12) tags.push(name);
  }

  const facts = [];
  if (code !== '') facts.push('番號 ' + code);
  if (maker !== '') facts.push('片商 ' + maker);
  if (actors.length > 0) facts.push('演員 ' + actors.join(' / '));

  // 演员在站点上有独立的作品集页（/actor/{名字}），可以点进作者二级页，
  // 所以 author 三件套按第一个演员填，不再是空串。
  const lead = meta && Array.isArray(meta.actor)
    ? meta.actor.filter(function (p) {
        return p && p.name && p.url;
      })[0]
    : null;
  const leadName = lead ? clean(lead.name) : '';
  const leadUrl = lead ? String(lead.url) : '';
  const leadId = leadName !== '' ? leadName : '';
  // 详情页顶部的时长角标 <span class="label">03:21:23</span>
  const durLabel = page.text.match(/<span class="label"[^>]*>([\d:]{4,12})<\/span>/);
  const published = meta && meta.uploadDate ? String(meta.uploadDate) : '';
  const onlineDate = /^\d{4}-\d{2}-\d{2}/.test(published) ? published.slice(0, 10) : '';

  return {
    drama: {
      id: host.dramaId(code),
      source: host.source,
      sourceId: code,
      title: title,
      name: title,
      desc: facts.join(' · '),
      intro: facts.join(' · '),
      cover: cover,
      tags: tags,
      totalEpisode: 1,
      episodeCount: 1,
      durationText: durLabel ? durLabel[1] : '',
      maker: maker,
      onlineDate: onlineDate,
      author: leadName,
      authorId: leadId,
      authorUrl: leadUrl,
      actors: actors,
      serial: code,
    },
    chapters: [
      {
        id: host.chapterId(code, '1'),
        source: host.source,
        title: '正片',
        currentEpisode: 1,
        pageUrl: SITE + '/videos/' + encodeURIComponent(code),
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

function playUrl(html) {
  const meta = videoObject(html);
  const address = meta && meta.contentUrl ? String(meta.contentUrl) : '';
  if (address.indexOf('http') !== 0) {
    throw new Error('詳情頁沒有解析到播放地址');
  }
  return address;
}

// 判断一段详情页 HTML 是否含有可用播放地址（不抛错）
function playUrlSafe(html) {
  try {
    const meta = videoObject(html);
    const address = meta && meta.contentUrl ? String(meta.contentUrl) : '';
    return address.indexOf('http') === 0;
  } catch (_) {
    return false;
  }
}

// 预拉 master playlist，解析各清晰度档位。
// av8d 的 1080p 分片高达 9~18MB / 单片 16.68 秒，手机网络下首个分片
// 下载常超 8 秒，会被 App 误判为 position_stalled 而停止播放；
// 720p 分片只有 ~0.86MB / 10 秒，480p 更小，秒开不卡。
// 因此这里只保留 <=720p 的档位，默认 720p。
function playlistLevels(master, referer) {
  let playlist = '';
  let base = master;
  try {
    const result = host.fetchPlaylist({ url: master, referer: referer });
    if (result) {
      playlist = result.playlist ? String(result.playlist) : '';
      if (result.url) base = String(result.url);
    }
  } catch (_) {
    playlist = '';
  }
  if (playlist.indexOf('#EXTM3U') < 0) return [];
  const levels = [];
  let quality = 0;
  for (const raw of playlist.replace(/\r/g, '').split('\n')) {
    const line = raw.trim();
    if (line.indexOf('#EXT-X-STREAM-INF:') === 0) {
      const resolution = line.match(/RESOLUTION=\d+x(\d+)/);
      quality = resolution ? Number(resolution[1]) : 0;
      continue;
    }
    if (line === '' || line.charAt(0) === '#') continue;
    let url = '';
    try {
      url = host.resolveUrl(base, line);
    } catch (_) {
      url = '';
    }
    // 只保留 720p 及以下，剔除会卡死的 1080p。
    // 再排除 TikTok SSAI 的广告档（ad-site 域名）：那些地址连不上，
    // 被选进备选只会让起播一直重试、卡在 position_stalled。
    if (url !== '' && quality > 0 && quality <= 720 && url.indexOf('ad-site') < 0) {
      levels.push({ url: url, quality: quality });
    }
    quality = 0;
  }
  levels.sort((a, b) => b.quality - a.quality);
  return levels;
}

// 组装一个带 playlist 内容的 media。关键点：只要 media.playlist 非空，
// App 的 nativeOpen 就会把它当作内存里的播放列表（entry.data），直接用
// nativeRewrite 改写分片地址，不再发网络请求抓 playlist。
// 因此命中缓存时绝不能再调用 prepareWebMedia —— 那个函数只要 URL 以
// .m3u8 结尾就会强制重抓一遍，正是「每次点播都要转 1 秒」的根因。
function buildMedia(chosen, levels, referer, credentials, playlist, finalUrl) {
  const variants = levels.map(function (lv) {
    return { url: lv.url, referer: referer, quality: lv.quality, credentials: credentials };
  });
  return {
    url: finalUrl || chosen.url,
    referer: referer,
    playlist: playlist || '',
    quality: chosen.quality || 0,
    credentials: credentials,
    variants: variants,
  };
}

function resolveMedia(task) {
  const code = sourceIdOf(task);
  if (code === '') throw new Error('AV8D 缺少影片編號');
  const referer = SITE + '/videos/' + encodeURIComponent(code);
  const credentials = { origin: SITE, referer: referer, userAgent: UA };

  // 命中完整播放缓存（档位 + 子 playlist 内容）：零网络请求、零 prepareWebMedia。
  // 子 playlist 里的分片地址是相对路径且不带 token，缓存它即可真正秒开。
  try {
    const cached = JSON.parse(host.cacheGet('play:' + code) || 'null');
    if (cached && cached.url && cached.playlist) {
      let levels = [];
      try {
        levels = JSON.parse(host.cacheGet('levels:' + code) || '[]');
      } catch (_) {}
      if (!Array.isArray(levels) || levels.length === 0) {
        levels = [{ url: cached.url, quality: cached.quality || 0 }];
      }
      return buildMedia(
        { url: cached.url, quality: cached.quality || 0 },
        levels, referer, credentials, cached.playlist, cached.url
      );
    }
  } catch (_) {}

  // 详情页里的 m3u8 地址带有时效 token。此前优先读 10 分钟缓存，
  // token 过期后会拿到 404 text/html，播放器报 Failed to open。
  // 因此点播放时强制重新抓详情页拿新 token；只有网络失败才回退缓存。
  let html = '';
  let fetched = false;
  try {
    html = get('/videos/' + encodeURIComponent(code)).text;
    if (html && playUrlSafe(html)) {
      fetched = true;
      try {
        host.cacheSet('page:' + code, html, PAGE_TTL);
      } catch (_) {}
    }
  } catch (_) {}
  if (!fetched) {
    try {
      html = host.cacheGet('page:' + code) || '';
    } catch (_) {}
  }

  const url = playUrl(html);

  // 解析 master 的档位，默认播 720p（分片小、秒开），不暴露 1080p。
  let levels = [];
  try {
    levels = playlistLevels(url, referer);
  } catch (_) {
    levels = [];
  }
  if (levels.length > 0) {
    const chosen = levels[0];
    // 抓一次选中的子 playlist 内容：这次请求会建立到 CDN 的连接，
    // 之后 App 播放器的首片 / 拖进度分片请求复用同一 transport 连接池，
    // 不再每次重新 TLS 握手（冷连接 1~2 秒，热连接 0.2 秒）。
    let playlist = '';
    let finalUrl = chosen.url;
    try {
      const result = host.fetchPlaylist({ url: chosen.url, referer: referer });
      if (result) {
        playlist = result.playlist ? String(result.playlist) : '';
        if (result.url) finalUrl = String(result.url);
      }
    } catch (_) {}
    // 缓存档位 + 子 playlist 内容，下次点播零网络。
    try {
      const slim = levels.map(function (lv) {
        return { url: lv.url, quality: lv.quality };
      });
      host.cacheSet('levels:' + code, JSON.stringify(slim), LEVEL_TTL);
      if (playlist) {
        host.cacheSet('play:' + code, JSON.stringify({
          url: finalUrl, playlist: playlist, quality: chosen.quality,
        }), LEVEL_TTL);
      }
    } catch (_) {}
    const media = buildMedia(chosen, levels, referer, credentials, playlist, finalUrl);
    if (playlist) return media;
    // 只在子 playlist 抓取失败时退回 prepareWebMedia 兜底（让它自己抓）。
    try {
      return host.prepareWebMedia({ url: finalUrl, referer: referer, quality: chosen.quality, credentials: credentials }, 'AV8D');
    } catch (_) {
      return { url: finalUrl, referer: referer, quality: chosen.quality, credentials: credentials };
    }
  }

  // 拉不到档位时退回 master 地址（交给 App/播放器自己选），
  // 至少不会因为解析失败而播不了。
  try {
    return host.prepareWebMedia(
      { url: url, referer: referer, quality: 1080, credentials: credentials },
      'AV8D'
    );
  } catch (_) {
    return { url: url, referer: referer, quality: 1080, credentials: credentials };
  }
}

// App 点「作者」时调用：演员作品集页 /actor/{名字}，支持 ?page=N
function authorPage(authorId, authorName, page) {
  const name = clean(authorName || '') || clean(authorId || '');
  if (name === '') return { items: [], hasMore: false };
  const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
  let path = '/actor/' + encodeURIComponent(name);
  if (n > 1) path += '?page=' + n;
  let body = '';
  try {
    body = get(path).text;
  } catch (error) {
    return { items: [], hasMore: false, warning: '作者页打不开：' + String((error && error.message) || error) };
  }
  const items = parseCards(body);
  return { items: items, hasMore: items.length >= 20 };
}

module.exports = {
  author: authorPage,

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
    const current = Number(page || 1) < 1 ? 1 : Number(page || 1);
    const response = get(listPath(category, current));
    const items = parseCards(response.text).map(toDrama);
    // 只有分类页会给出「下一页」链接（?page=N）；首页（最新）是单页展示，
    // 传 ?page= 也返回同一批内容。原来用「条数 >= 20」判断还有没有更多，
    // 首页一次给 68 条，于是被当成无限列表：滚到底反复请求同一页，
    // 界面就一直转圈不出内容。改成看站点有没有真的给出下一页链接。
    return {
      items: items,
      hasMore: items.length > 0 && hasNextPage(response.text, current),
    };
  },

  search(page, query) {
    const kw = clean(query || '');
    if (kw === '') return { items: [], hasMore: false };
    const n = Number(page || 1) < 1 ? 1 : Number(page || 1);
    // 站点搜索是 GET /search?s={关键词}&page={n}，卡片结构与列表页一致
    // （video-img-box，24 条/页），直接复用 parseCards / toDrama / hasNextPage。
    let response;
    try {
      response = get('/search?s=' + encodeURIComponent(kw) + (n > 1 ? '&page=' + n : ''), SITE + '/');
    } catch (error) {
      return { items: [], hasMore: false, warning: '搜索失败：' + String((error && error.message) || error) };
    }
    const items = parseCards(response.text).map(toDrama);
    return { items: items, hasMore: items.length > 0 && hasNextPage(response.text, n) };
  },

  detail: detail,

  resolveMedia: resolveMedia,
};
