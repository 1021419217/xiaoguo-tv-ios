// Javrate —— 服务端渲染的 HTML 站。
//   列表  /movie/new、/movie/new/{page}-2-1/、/menu/{uncensored|censored|chinese}
//   卡片  <a class="… movie-card-link" href="/movie/detail/{uuid}.html" title="…">
//   详情  /movie/detail/{uuid}.html 里只有一个 <iframe id="v2-player" src="/player/v2?payload=…">
//   播放  请求该 iframe，页面初始化参数里带 signedUrl（指向 playlist.m3u8），
//         但 token 的 expires 只有约 30 秒，必须现取现用，不能缓存。

const SITE = 'https://www.javrate.com';
const HOST = 'javrate.com';
const HOST_ALT = 'www.javrate.com';
const UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
const PAGE_TTL = 10 * 60 * 1000;

// 站点翻页链接格式：{path}/{分类ID}-2-{页码}（第一段是固定分类ID，第三段才是页码）。
// 旧代码把页码放第一段、第三段写死 1（如 /menu/censored/2-2-1/），
// 站点会当成「分类ID=2 的第1页」，越界后静默回退首页 → App 反复拿到同一批 → 加载按钮疯狂转圈。
// 分类ID 与总页数均从各分类第一页的 data-page-info / 末页链接实测得到。
const CATEGORIES = [
  { id: 'latest', name: '最新', path: '/movie/new/2-2-1/', catId: '2', pages: 2 },
  { id: 'today', name: '今日優選', path: '/movie/new/1-2-1/', catId: '1', pages: 2 },
  { id: 'popular', name: '最多人看', path: '/movie/new/3-2-1/', catId: '3', pages: 2 },
  { id: 'uncensored', name: '無碼', path: '/menu/uncensored', catId: '5', pages: 163 },
  { id: 'censored', name: '有碼', path: '/menu/censored', catId: '5', pages: 1510 },
  { id: 'chinese', name: '中文字幕', path: '/menu/chinese', catId: '5', pages: 85 },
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

// Cloudflare：清单声明 browserFingerprint，App 用浏览器指纹请求；
// 用户过完人机验证后，host.challengeUA / challengeCookie 给出凭据，必须成对使用。
function agent() {
  return host.challengeUA(HOST) || host.challengeUA(HOST_ALT) || UA;
}

function cookieHeader() {
  return host.challengeCookie(HOST) || host.challengeCookie(HOST_ALT) || '';
}

function looksLikeChallenge(text) {
  const head = String(text || '').slice(0, 6000);
  return /_cf_chl_opt|cf-chl-|just a moment|attention required|checking your browser|verify you are human|请稍候|請稍候/i.test(head);
}

function get(path, referer) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  const headers = {
    'User-Agent': agent(),
    Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
    Referer: referer || SITE + '/',
  };
  const cookie = cookieHeader();
  if (cookie) headers.Cookie = cookie;
  let response = null;
  try {
    response = host.fetch({
      method: 'GET',
      url: url,
      headers: headers,
      anyStatus: true,
      followRedirects: true,
      timeoutMs: 20000,
    });
  } catch (error) {
    throw new Error('Javrate 连接失败：' + String((error && error.message) || error));
  }
  const status = response.status || 0;
  const body = response.body || '';
  // 站点在 Cloudflare 后面：403/503 且页面是挑战页时，告诉用户去验证，
  // 验证通过后 challengeCookie 会带 cf_clearance，再次请求即可放行。
  if (looksLikeChallenge(body)) {
    throw new Error('Javrate 需要人机验证，请在模块页点「去验证」完成后再试');
  }
  if (status < 200 || status >= 300) {
    throw new Error('Javrate 返回 HTTP ' + status + '（' + path + '）');
  }
  return { text: body, url: response.url || url };
}

// 搜索：/search/A片/{关键词}/?tab=movie&page={n}（站点自己的分页链接就是这格式）
function searchPath(page, query) {
  const target = Math.max(1, Number(page) || 1);
  const word = encodeURIComponent(String(query || '').trim());
  return '/search/' + encodeURIComponent('A片') + '/' + word + '/?tab=movie&page=' + target;
}

// 从页面 data-page-info 读真实总页数（「第 X 頁 / 共 N 頁」，N 为 HTML 实体编码）。
// 站点对越界页码会静默回退首页且仍返回 20 条，只能靠这个总数准确判断末页。
function totalPages(html) {
  const m = /data-page-info="([^"]*)"/.exec(String(html || ''));
  if (!m) return 0;
  const text = decodeEntities(m[1]);
  const n = /共\s*(\d+)\s*頁/.exec(text);
  return n ? Number(n[1]) : 0;
}

// 从页面分页链接里读最大页码，避免「满 40 条其实已到最后一页」误判 hasMore
function maxPageLink(html) {
  let max = 1;
  const re = /[?&]page=(\d+)/g;
  let matched;
  while ((matched = re.exec(String(html || ''))) !== null) {
    const n = Number(matched[1]);
    if (n > max) max = n;
  }
  return max;
}

function listPath(category, page) {
  const entry =
    CATEGORIES.filter(function (item) {
      return item.id === category;
    })[0] || CATEGORIES[0];
  const target = !page || page <= 1 ? 1 : Number(page);
  // 第一页用分类入口路径；翻页用 {base}/{catId}-2-{target}（第三段才是页码）。
  const base = entry.path.replace(/\d+-2-\d+\/?$/, '').replace(/\/$/, '');
  if (target === 1) return entry.path;
  return base + '/' + entry.catId + '-2-' + target;
}

function parseCards(html) {
  const out = [];
  const seen = {};
  const re = /<a[^>]*class="[^"]*movie-card-link[^"]*"[^>]*>/g;
  let matched;
  while ((matched = re.exec(String(html || ''))) !== null) {
    const tag = matched[0];
    const href = /href="([^"]+)"/.exec(tag);
    if (!href) continue;
    const uuid = /\/movie\/detail\/([^"\/]+)\.html/.exec(href[1]);
    if (!uuid) continue;
    const id = uuid[1];
    if (seen[id]) continue;
    seen[id] = 1;

    const tail = html.slice(matched.index, matched.index + 900);
    const image = /<img[^>]*src="([^"]+)"/.exec(tail);
    const titled = /title="([^"]*)"/.exec(tag);
    const code = /data-movie-code="([^"]*)"/.exec(tag);
    const title = decodeEntities(titled ? titled[1] : '') || (code ? code[1] : id);

    out.push({
      sourceId: id,
      title: title,
      cover: image ? image[1] : '',
      code: code ? code[1] : '',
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
    desc: item.code || '',
    intro: '',
    cover: item.cover,
    totalEpisode: 1,
    episodeCount: 1,
    serial: item.code || '',
  };
}

function detailPath(sourceId) {
  return '/movie/detail/' + encodeURIComponent(sourceId) + '.html';
}

function playerUrl(html) {
  const matched =
    /<iframe[^>]*id="v2-player"[^>]*src="([^"]+)"/.exec(html) ||
    /<iframe[^>]*src="([^"]*\/player\/v2[^"]*)"/.exec(html);
  if (!matched) {
    const peek = String(html || '').replace(/\s+/g, ' ').slice(0, 180);
    throw new Error('詳情頁沒有播放器｜' + String(html || '').length + ' 字节｜' + peek);
  }
  const src = matched[1];
  return src.indexOf('http') === 0 ? src : SITE + src;
}

function signedUrlOf(html) {
  const matched = /signedUrl:\s*'([^']+)'/.exec(html) || /"signedUrl"\s*:\s*"([^"]+)"/.exec(html);
  if (!matched) {
    const peek = String(html || '').replace(/\s+/g, ' ').slice(0, 180);
    throw new Error('播放器頁面沒有解析到播放地址｜' + String(html || '').length + ' 字节｜' + peek);
  }
  return String(matched[1]).replace(/\\\//g, '/');
}

/// 详情页的 VideoObject 结构化数据（含 duration/actor/uploadDate）
function videoObject(html) {
  const blocks = String(html || '').match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g) || [];
  for (const block of blocks) {
    const body = block.replace(/^<script[^>]*>/, '').replace(/<\/script>$/, '');
    let data = null;
    try {
      data = JSON.parse(body);
    } catch (error) {
      continue;
    }
    if (data && data["@type"] === "VideoObject") return data;
    if (Array.isArray(data)) {
      for (const item of data) {
        if (item && item["@type"] === "VideoObject") return item;
      }
    }
  }
  return null;
}

/// ISO8601 时长 PT2H50M6S → 2:50:06
function isoDurationText(iso) {
  const m = /^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/.exec(String(iso || ""));
  if (!m) return "";
  const h = Number(m[1] || 0);
  const mi = Number(m[2] || 0);
  const se = Number(m[3] || 0);
  const pad = (n) => (n < 10 ? "0" + n : String(n));
  if (h > 0) return h + ":" + pad(mi) + ":" + pad(se);
  if (mi > 0) return mi + ":" + pad(se);
  return se > 0 ? "0:" + pad(se) : "";
}

function detail(sourceId) {
  const id = String(sourceId || '').trim();
  if (id === '') throw new Error('Javrate 缺少影片 ID');
  const page = get(detailPath(id));
  try {
    host.cacheSet('page:' + id, page.text, PAGE_TTL);
  } catch (_) {}

  const title =
    decodeEntities((/<h1[^>]*>([\s\S]{0,200}?)<\/h1>/.exec(page.text) || [])[1] || '') ||
    decodeEntities((/<meta[^>]*property="og:title"[^>]*content="([^"]*)"/.exec(page.text) || [])[1] || '') ||
    id;
  const cover =
    (/<meta[^>]*property="og:image"[^>]*content="([^"]*)"/.exec(page.text) || [])[1] || '';

  // 站点把片商名写成 HTML 实体（href="/issuer/&#x868A;&#x9999;&#x793E;"），
  // 老正则把实体里的 # 当 URL 片段符排除，导致 maker 一直是空。先放宽字符再解码。
  const issuer = /href="\/issuer\/([^"?\/]+)"/.exec(page.text);
  const maker = issuer ? decodeEntities(issuer[1]) : '';

  const tags = [];
  // 站点标签是 <a href="/keywords/movie/{标签}" title="&#x...;"> <span>标签</span></a>，
  // 名字在 title 属性和嵌套 span 里；老正则取 > 后紧邻文本，拿到的是换行空白。
  const tagLinks = page.text.match(/<a[^>]*href="\/keywords\/[^"]*"[^>]*>[\s\S]{0,300}?<\/a>/g) || [];
  for (const entry of tagLinks) {
    const titled = /title="([^"]+)"/.exec(entry);
    const span = /<span[^>]*>([^<]+)<\/span>/.exec(entry);
    const name = decodeEntities(titled ? titled[1] : (span ? span[1] : ''));
    if (name !== '' && name !== '分類找片' && tags.indexOf(name) < 0 && tags.length < 12) tags.push(name);
  }

  // 结构化数据里的时长、日期、演员（页面上是 JS 渲染，只有 JSON-LD 稳定可取）
  const vo = videoObject(page.text);
  const actors = [];
  if (vo && Array.isArray(vo.actor)) {
    for (const person of vo.actor) {
      const name = person && person.name ? String(person.name).trim() : "";
      if (name !== "" && actors.indexOf(name) < 0 && actors.length < 12) actors.push(name);
    }
  }
  const onlineDate = vo && vo.uploadDate ? String(vo.uploadDate).slice(0, 10) : "";
  const durationText = vo ? isoDurationText(vo.duration) : "";

  // 站点把女优做成 /actor/detail/{uuid}.html 作品页，这才是「作者胶囊」该去的地方。
  // 老版本把片商名塞进 author，用户点「唯井真寻」时 author() 拿名字去请求
  // /issuer/唯井真寻 → 404（那是片商路径，女优根本没有片商页）。
  const firstActor = vo && Array.isArray(vo.actor)
    ? vo.actor.filter(function (p) { return p && actors.indexOf(String(p.name || '').trim()) >= 0; })[0]
    : null;
  const actorUrlText = firstActor && firstActor.url ? String(firstActor.url) : '';
  const actorId = (/actor\/detail\/([a-f0-9-]+)\.html/.exec(actorUrlText) || [])[1] || '';
  const authorName = actorId ? actors[0] : maker;
  const authorId = actorId || (issuer ? decodeEntities(issuer[1]) : '');
  // /actor/detail/{uuid} 是女优资料页（只有 20 条摘要，?page= 无效）；
  // /actor/movie/{uuid} 才是完整作品集（实测 53 部、每页 20、翻页零重叠）。
  const authorUrl = actorId
    ? SITE + '/actor/movie/' + actorId + '.html'
    : (issuer ? SITE + '/issuer/' + encodeURIComponent(authorId) : '');

  const drama = {
      id: host.dramaId(id),
      source: host.source,
      sourceId: id,
      title: title,
      name: title,
      desc: '',
      intro: '',
      cover: cover,
      tags: tags,
      totalEpisode: 1,
      episodeCount: 1,
      author: authorName,
      // 片商单独放 maker，女优作为作者入口；两者互不覆盖
      maker: maker,
      authorId: authorId,
      authorUrl: authorUrl,
  };
  if (actors.length > 0) drama.actors = actors;
  if (onlineDate !== "") drama.onlineDate = onlineDate;
  if (durationText !== "") drama.durationText = durationText;

  return {
    drama: drama,
    chapters: [
      {
        id: host.chapterId(id, '1'),
        source: host.source,
        title: '正片',
        currentEpisode: 1,
        pageUrl: SITE + detailPath(id),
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

// master 里的子列表与分片都是相对路径，且服务端要求 token 出现在每个请求上。
// 这里把子列表和分片全部改写成「绝对地址 + token」的播放列表再交给播放器，
// 否则播放器按相对路径请求会直接 403。
function rewritePlaylist(text, base, query) {
  const lines = String(text || '').split('\n');
  const out = [];
  for (const line of lines) {
    const trimmed = line.trim();
    if (trimmed === '' || trimmed.charAt(0) === '#') {
      out.push(line);
      continue;
    }
    let address = trimmed.indexOf('http') === 0 ? trimmed : host.resolveUrl(base, trimmed);
    if (query !== '' && address.indexOf('?') < 0) address += '?' + query;
    out.push(address);
  }
  return out.join('\n');
}

function resolveMedia(task) {
  const id = sourceIdOf(task);
  if (id === '') throw new Error('Javrate 缺少影片 ID');

  // signedUrl 的 token 只有约 30 秒有效，这里每次都重新走详情页与播放器页。
  const page = get(detailPath(id));
  const player = get(playerUrl(page.text), SITE + detailPath(id));
  const masterUrl = signedUrlOf(player.text);
  const queryIndex = masterUrl.indexOf('?');
  const query = queryIndex >= 0 ? masterUrl.slice(queryIndex + 1) : '';

  const master = host.fetchText({
    url: masterUrl,
    referer: SITE + '/',
    userAgent: UA,
    timeoutMs: 15000,
  });
  const renditions = String(master.body || '')
    .split('\n')
    .map(function (line) {
      return line.trim();
    })
    .filter(function (line) {
      return line !== '' && line.charAt(0) !== '#';
    });
  if (renditions.length === 0) {
    throw new Error('播放列表是空的（' + String(master.body || '').length + ' 字节）');
  }

  const referer = SITE + '/';
  const credentials = { origin: SITE, referer: referer, userAgent: UA };

  // 每条清晰度都要单独抓子列表并改写：分片必须带 token，播放器不会自己补。
  const medias = [];
  for (const rendition of renditions) {
    const subUrl =
      host.resolveUrl(masterUrl, rendition) + (query === '' ? '' : '?' + query);
    const sub = host.fetchText({
      url: subUrl,
      referer: referer,
      userAgent: UA,
      timeoutMs: 15000,
    });
    const quality = /1080/.test(rendition) ? 1080 : /720/.test(rendition) ? 720 : 0;
    medias.push({
      url: subUrl,
      playlist: rewritePlaylist(sub.body, subUrl, query),
      quality: quality,
    });
  }
  medias.sort(function (left, right) {
    return right.quality - left.quality;
  });

  const primary = medias[0];
  const variants = [];
  for (let index = 1; index < medias.length; index++) {
    variants.push({
      url: medias[index].url,
      playlist: medias[index].playlist,
      quality: medias[index].quality,
      referer: referer,
      credentials: credentials,
    });
  }

  return {
    url: primary.url,
    playlist: primary.playlist,
    referer: referer,
    quality: primary.quality || 1080,
    credentials: credentials,
    variants: variants,
  };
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
    const target = !page || page <= 1 ? 1 : Number(page);
    const path = listPath(category, page);
    const response = get(path);
    const entry =
      CATEGORIES.filter(function (item) {
        return item.id === category;
      })[0] || CATEGORIES[0];
    // 用页面 page-info 的真实总页数判断边界；站点对越界页码静默回退首页，
    // 若还按 items.length>=20 判 hasMore，App 会无限加载同一批 → 按钮疯狂转圈。
    let total = totalPages(response.text) || entry.pages || 0;
    if (target > total) return { items: [], hasMore: false };
    const items = parseCards(response.text).map(toDrama);
    if (items.length === 0) {
      const peek = String(response.text || '').replace(/\s+/g, ' ').slice(0, 200);
      throw new Error('列表没有解析到内容｜' + response.text.length + ' 字节｜' + peek);
    }
    return { items: items, hasMore: target < total && items.length >= 20 };
  },

  search(page, query) {
    const word = String(query || '').trim();
    if (word === '') return { items: [], hasMore: false };
    const target = (page || 1) <= 1 ? 1 : page;
    const response = get(searchPath(target, word));
    const items = parseCards(response.text).map(toDrama);
    return { items: items, hasMore: maxPageLink(response.text) > target };
  },

  // 作者入口两路：女优走 /actor/detail/{uuid}.html，片商走 /issuer/{名字}。
  // authorId 是 uuid 时是女优；否则按片商处理，片商页不存在再用搜索兜底。
  author(authorId, authorName, page) {
    const id = String(authorId || '').trim();
    const name = String(authorName || '').trim();
    const target = (page || 1) <= 1 ? 1 : page;
    const isActor = /^[a-f0-9-]{8,}$/i.test(id);
    if (!isActor && id === '' && name === '') {
      return { items: [], hasMore: false, warning: '缺少作者' };
    }
    if (isActor) {
      // 完整作品集 /actor/movie/{uuid}.html?page=N，每页 20 部、翻页零重叠；
      // /actor/detail/{uuid} 只是资料页，?page= 会重复返回同一批 20 部。
      const response = get('/actor/movie/' + encodeURIComponent(id) + '.html?page=' + target);
      const items = parseCards(response.text).map(toDrama);
      return { items: items, hasMore: items.length >= 20 };
    }
    const key = id || name;
    let response = null;
    try {
      response = get('/issuer/' + encodeURIComponent(key) + '?page=' + target + '&sort=5');
    } catch (error) {
      // 片商页 404：多半传进来的是女优名（老版本缓存的 authorId），用搜索兜底
      response = get(searchPath(target, key));
    }
    let items = parseCards(response.text).map(toDrama);
    if (items.length === 0) {
      // 片商页存在但空：再用搜索兜底一次
      response = get(searchPath(target, key));
      items = parseCards(response.text).map(toDrama);
    }
    if (items.length === 0) {
      return { items: [], hasMore: false, warning: '沒有找到作品：' + key };
    }
    return { items: items, hasMore: maxPageLink(response.text) > target || items.length >= 40 };
  },

  detail: detail,

  resolveMedia: resolveMedia,
};
