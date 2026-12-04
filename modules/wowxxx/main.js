// WOWXXX.TO（原 WOW.XXX）中文站：KVS 模板，服务端渲染。
// 真实入口（全部以 curl 完整浏览器指纹实测）：
//   首页/最新   /zh/ 、/zh/latest-updates/{page}/
//   分类        /zh/categories/{slug}/{page}/
//   排名        /zh/top-rated/{page}/ 、/zh/most-popular/{page}/
//   搜索        /zh/search/{关键词}/relevance/{page}/
//   女优作品页  /zh/models/{slug}/{page}/
//   详情        /zh/videos/{slug}/      —— 只认 slug，数字 ID 是 404
//   播放地址    /zh/embed/{数字 ID} 也能出，但没有演员/标签信息，所以不用
// 详情页 JSON-LD 有 uploadDate / duration / 观看数；信息区有女优、片商、Network、类别。
// 视频是带时效 token 的 /zh/get_file/ 直链，会 302 到绑定 IP 的 CDN，
// 所以 resolveMedia 每次重新取详情刷新地址，避免收藏后放旧 token 播不了。

const SITE = 'https://www.wowxxx.to';
const LANG = '/zh';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36';
const CARD_LIMIT = 40;
// 站点有 356 个分类，全塞进首页 tab 会像之前的 viral 那样切页卡死。
// 2026-12-02 实测逐个统计站点分类页：当前索引前 97 个分类中 33 个视频数 <50
// （taxi 0 个、amsterdam 1 个、另有 24 个只有 24 个视频），按用户要求剔除。
// 下面是保留的 64 个（每个 >=168 个视频）+ 3 个精选入口 = 67 个，静态固化避免每次
// categories() 抓站点索引页，也避免新出现的冷门类目混进来。
const MIN_CATEGORY_VIDEOS = 50;

const FEATURED = [
  { id: 'latest', name: '最新' },
  { id: 'top-rated', name: '最佳' },
  { id: 'most-popular', name: '热门' },
];
const FEATURED_IDS = ['latest', 'top-rated', 'most-popular'];

const CATEGORIES = [
  { id: '18-years-old', name: '18岁' },
  { id: '19-years-old', name: '19岁' },
  { id: '50', name: '50+' },
  { id: '60', name: '60+' },
  { id: '69', name: '69' },
  { id: 'animation', name: 'Animation' },
  { id: 'cfnm', name: 'CFNM' },
  { id: 'condom', name: 'Condom' },
  { id: 'corporal-punishment', name: 'Corporal Punishment' },
  { id: 'curly', name: 'Curly' },
  { id: 'facefucking', name: 'Facefucking' },
  { id: 'fff', name: 'FFF+' },
  { id: 'ffm', name: 'FFM' },
  { id: 'flogging', name: 'Flogging' },
  { id: 'gangbang', name: 'Gangbang' },
  { id: 'gilf', name: 'GILF' },
  { id: 'hd', name: 'HD' },
  { id: 'milf', name: 'MILF' },
  { id: 'mmf', name: 'MMF (2男1女)' },
  { id: 'mmff', name: 'MMFF (2 男 2 女)' },
  { id: 'mmmf', name: 'MMMF (3 男 2 女)' },
  { id: 'pawg', name: 'PAWG（丰满大白屁股白人女孩' },
  { id: 'pov', name: 'POV (视点' },
  { id: 'role-play', name: 'Role Play' },
  { id: 'shemale', name: 'Shemale' },
  { id: 'shemale-fuck-guy', name: 'Shemale Fuck Guy' },
  { id: 'shemale-fuck-shemale', name: 'Shemale Fuck Shemale' },
  { id: 'taboo', name: 'タブー' },
  { id: 'thong', name: '丁字裤' },
  { id: 'threesome', name: '三人行' },
  { id: 'spit-roast', name: '上下同插式' },
  { id: 'stockings', name: '丝袜' },
  { id: 'medium-tits', name: '中奶' },
  { id: 'titty-fuck', name: '乳交' },
  { id: 'nipples', name: '乳头' },
  { id: 'cum-on-tits', name: '乳房上的精液' },
  { id: 'asian', name: '亚洲的' },
  { id: 'swap', name: '交换' },
  { id: 'pussy-to-mouth', name: '从屄到嘴' },
  { id: 'missionary', name: '传教士式' },
  { id: 'creampie', name: '体内射精' },
  { id: 'sport', name: '体育运动' },
  { id: 'gagging', name: '作呕' },
  { id: 'russian', name: '俄罗斯的' },
  { id: 'babysitter', name: '保姆' },
  { id: 'trimmed', name: '修整过的屄' },
  { id: 'dildo', name: '假阳具' },
  { id: 'fitness', name: '健身' },
  { id: 'gym', name: '健身房' },
  { id: 'voyeur', name: '偷窥' },
  { id: 'freeuse', name: '免费使用' },
  { id: 'public', name: '公共场合' },
  { id: 'cheating', name: '出轨' },
  { id: 'uniform', name: '制服' },
  { id: 'shaved', name: '剃过毛的' },
  { id: 'office', name: '办公室' },
  { id: 'spooning', name: '勺子性姿势' },
  { id: 'hungarian', name: '匈牙利' },
  { id: 'doctor', name: '医生' },
  { id: 'cougar', name: '半老徐娘' },
  { id: 'raw', name: '原始视频' },
  { id: 'double-blowjob', name: '双口活' },
  { id: 'bisexual', name: '双性恋者' },
  { id: 'double-penetration', name: '双插入' },
];

function trim(value) {
  return String(value == null ? '' : value).replace(/\s+/g, ' ').trim();
}

function decodeHtml(text) {
  const named = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' };
  return String(text == null ? '' : text).replace(/&(#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/g, (entity, body) => {
    if (body.charAt(0) === '#') {
      const hex = body.charAt(1) === 'x' || body.charAt(1) === 'X';
      const code = parseInt(hex ? body.slice(2) : body.slice(1), hex ? 16 : 10);
      return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : entity;
    }
    return Object.prototype.hasOwnProperty.call(named, body) ? named[body] : entity;
  });
}

function clean(html) {
  return trim(decodeHtml(String(html || '').replace(/<[^>]*>/g, ' ')));
}

function truncate(text, limit) {
  const value = trim(text);
  const characters = Array.from(value);
  return characters.length <= limit ? value : characters.slice(0, limit).join('') + '...';
}

function unslug(value) {
  try {
    return decodeURIComponent(trim(value));
  } catch (error) {
    return trim(value);
  }
}

function fetchPage(path) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  let response = null;
  try {
    response = host.fetchText({ url, referer: SITE + LANG + '/', userAgent: UA });
  } catch (error) {
    throw new Error('WOWXXX 连接失败：' + String((error && error.message) || error));
  }
  return (response && response.body) || '';
}

function pageNumber(page) {
  const value = Number(page);
  return value > 0 && value < 100000 ? Math.floor(value) : 1;
}

function pageSuffix(page) {
  const current = pageNumber(page);
  return current > 1 ? current + '/' : '';
}

function hasNextPage(html) {
  const matched = String(html || '').match(/<div class="pagination"[^>]*>([\s\S]*?)<\/div>\s*<\/div>/);
  if (!matched) return false;
  return /class="next"[\s\S]{0,200}?<a/.test(matched[1]);
}

// ---------- 列表卡片 ----------

function cardBlocks(html) {
  return String(html || '').split('<div class="item">').slice(1);
}

function cardValue(block, pattern, index) {
  const matched = block.match(pattern);
  return matched ? trim(matched[index || 1]) : '';
}

function cardDuration(block) {
  const matched = block.match(/<span class="duration">([\s\S]{0,60}?)<\/span>/);
  if (!matched) return '';
  const time = clean(matched[1]).match(/(\d{1,2}:\d{2}(?::\d{2})?)/);
  return time ? time[1] : '';
}

// 站点有两种封面写法：列表页多为 data-src="...jpg"（lazyload），
// 置顶/最新几条直接写 src="https://img.wowxxx.to/.../medium@2x/"（目录式、无扩展名）。
function cardCover(block) {
  const matched = block.match(/data-src="([^"]+)"/) || block.match(/<img[^>]+src="([^"]+)"/i);
  if (!matched) return '';
  let url = decodeHtml(trim(matched[1]));
  if (/^data:/i.test(url)) return '';
  if (!/^https?:\/\//i.test(url) && url.indexOf('//') !== 0) return '';
  // 置顶卡片的 src 只是目录（.../medium@2x/），站点 JS 会补 1.jpg；
  // 裸目录实测 404，模块侧补齐，否则这几张封面永远加载不出来。
  if (url.charAt(url.length - 1) === '/' && /img\.wowxxx\.to\//i.test(url)) url += '1.jpg';
  return url;
}

// 演员链接是 class="models__item"，片商链接是 class="models__item thumb_cs"，两者要分开。
function cardLinks(block, type) {
  const pattern = new RegExp('<a[^>]+class="models__item[^"]*"[^>]+href="[^"]*/zh/' + type + '/([^"/?#]+)/?"[^>]*>([\\s\\S]{0,220}?)</a>', 'gi');
  const out = [];
  let match = null;
  while ((match = pattern.exec(block)) !== null) {
    if (type === 'sites' && match[0].indexOf('thumb_cs') < 0) continue;
    if (type === 'models' && match[0].indexOf('thumb_cs') >= 0) continue;
    const name = clean(match[2]);
    if (name === '') continue;
    const entry = { id: unslug(match[1]), name: truncate(name, 64) };
    if (!out.some((item) => item.id === entry.id)) out.push(entry);
  }
  return out;
}

function parseCards(html, options) {
  const settings = options || {};
  const items = [];
  const seen = {};
  const blocks = cardBlocks(html);
  for (let i = 0; i < blocks.length; i++) {
    const block = blocks[i];
    const link = block.match(/href="[^"]*\/zh\/videos\/([^"/?#]+)\/?"/);
    if (!link) continue;
    const slug = unslug(link[1]);
    if (slug === '' || seen[slug]) continue;
    if (slug === 'undefined' || slug === '#') continue;
    const title = truncate(cardValue(block, /<strong class="title">([\s\S]{0,400}?)<\/strong>/), 256);
    if (title === '') continue;
    const cover = cardCover(block);
    const numericId = cardValue(block, /data-object_id="(\d+)"/);
    const models = cardLinks(block, 'models');
    const sites = cardLinks(block, 'sites');
    const durationText = cardDuration(block);

    const item = {
      id: host.dramaId(slug),
      source: host.source,
      sourceId: slug,
      title,
      name: title,
      cover: decodeHtml(cover),
      coverUrl: decodeHtml(cover),
      categoryName: truncate(settings.categoryName || '', 32) || '视频',
      channelName: 'WOWXXX',
      durationText,
      actors: models.map((entry) => entry.name),
    };
    if (models.length > 0) {
      item.author = models[0].name;
      item.authorId = models[0].id;
      item.authorUrl = SITE + LANG + '/models/' + encodeURIComponent(models[0].id) + '/';
    } else if (settings.authorName) {
      item.author = settings.authorName;
      item.authorId = settings.authorId || '';
      item.authorUrl = settings.authorUrl || '';
    }
    if (sites.length > 0) item.maker = sites[0].name;
    if (settings.authorId) {
      item.authorId = settings.authorId;
      item.author = settings.authorName || item.author || '';
      item.authorUrl = settings.authorUrl || item.authorUrl || '';
    }
    seen[slug] = true;
    items.push(item);
    if (items.length >= CARD_LIMIT) break;
  }
  return items;
}

function listPage(path, options) {
  const html = fetchPage(path);
  const items = parseCards(html, options);
  return { items, hasMore: items.length > 0 && hasNextPage(html) };
}

// ---------- 入口 ----------

function categories() {
  // 静态白名单：每个类目实测 >= MIN_CATEGORY_VIDEOS 个视频（2026-12-02），
  // 直接在模块里返回，不再每次抓站点索引，避免首页加载多一次请求 + 冷门类目混入。
  // 站点新增类目不会自动出现，下一次审计后再补。
  return FEATURED.concat(CATEGORIES);
}

function validCategory(category) {
  return true;
}

function catalogPage(page, category) {
  const id = trim(category);
  const suffix = pageSuffix(page);
  if (id === '' || id === 'latest') {
    return listPage(LANG + '/latest-updates/' + suffix, { categoryName: '最新' });
  }
  if (FEATURED_IDS.indexOf(id) >= 0) {
    return listPage(LANG + '/' + id + '/' + suffix, { categoryName: '' });
  }
  return listPage(LANG + '/categories/' + encodeURIComponent(id) + '/' + suffix, { categoryName: id });
}

function search(page, query) {
  const keyword = trim(query);
  if (keyword === '' || keyword.length > 120) return { items: [], hasMore: false };
  return listPage(LANG + '/search/' + encodeURIComponent(keyword) + '/relevance/' + pageSuffix(page), {
    categoryName: '搜索',
  });
}

function author(authorId, authorName, page) {
  const id = trim(authorId);
  if (id === '') return { items: [], hasMore: false };
  const name = truncate(trim(authorName), 64) || id;
  return listPage(LANG + '/models/' + encodeURIComponent(id) + '/' + pageSuffix(page), {
    authorId: id,
    authorName: name,
    authorUrl: SITE + LANG + '/models/' + encodeURIComponent(id) + '/',
    categoryName: '作品',
  });
}

// ---------- 详情 ----------

function isoDuration(value) {
  const matched = String(value || '').match(/^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/);
  if (!matched) return '';
  const hours = Number(matched[1] || 0);
  const minutes = Number(matched[2] || 0);
  const seconds = Number(matched[3] || 0);
  const pad = (number) => (number < 10 ? '0' + number : String(number));
  return hours > 0
    ? hours + ':' + pad(minutes) + ':' + pad(seconds)
    : minutes + ':' + pad(seconds);
}

function jsonLd(html) {
  const matched = String(html || '').match(/<script[^>]*application\/ld\+json[^>]*>([\s\S]*?)<\/script>/i);
  if (!matched) return {};
  try {
    return JSON.parse(decodeHtml(matched[1]).trim());
  } catch (error) {
    return {};
  }
}

function infoLinks(html, className, type) {
  const pattern = new RegExp('<a[^>]+class="' + className + '"[^>]+href="[^"]*/zh/' + type + '/([^"/?#]+)/?"[^>]*>([\\s\\S]{0,200}?)</a>', 'gi');
  const out = [];
  let match = null;
  while ((match = pattern.exec(html)) !== null) {
    const name = truncate(clean(match[2]), 64);
    if (name === '') continue;
    const entry = { id: unslug(match[1]), name };
    if (!out.some((item) => item.id === entry.id)) out.push(entry);
  }
  return out;
}

function videoSources(html) {
  const pattern = /<source[^>]+src=['"]([^'"]+)['"][^>]*label=["']([^"']+)["']/gi;
  const out = [];
  let match = null;
  while ((match = pattern.exec(html)) !== null) {
    const url = decodeHtml(match[1]);
    const label = trim(match[2]);
    const quality = Number(label.replace(/[^0-9]/g, '')) || 0;
    if (!/^https?:\/\//i.test(url)) continue;
    if (!out.some((item) => item.url === url)) out.push({ url, label, quality });
  }
  return out;
}

// 优先 720p，其次 1080p，再取最高档：兼顾清晰度和首屏缓冲。
function pickSource(sources) {
  if (sources.length === 0) return null;
  const preferred = sources.filter((item) => item.quality === 720);
  if (preferred.length > 0) return preferred[0];
  const hd = sources.filter((item) => item.quality === 1080);
  if (hd.length > 0) return hd[0];
  let best = sources[0];
  for (let i = 1; i < sources.length; i++) {
    if (sources[i].quality > best.quality) best = sources[i];
  }
  return best;
}

function detail(sourceId) {
  const slug = unslug(sourceId);
  if (slug === '' || !/^[a-z0-9][a-z0-9._-]{0,199}$/i.test(slug)) {
    throw new Error('WOWXXX 内容 ID 无效');
  }
  const pageUrl = SITE + LANG + '/videos/' + encodeURIComponent(slug) + '/';
  const html = fetchPage(pageUrl);
  if (html.indexOf('<div id="tab_video_info"') < 0) throw new Error('WOWXXX 详情不存在或站点已改版');

  const structured = jsonLd(html);
  const rawTitle = trim((html.match(/<title[^>]*>([\s\S]*?)<\/title>/i) || [])[1] || structured.name || '');
  const title = truncate(rawTitle.replace(/\s*免费A片[\s\S]*$/, '').replace(/^\[[^\]]*\]\s*-\s*/, ''), 256)
    || truncate(structured.name || '', 256);
  if (title === '') throw new Error('WOWXXX 详情缺少标题');

  const info = (html.match(/<div id="tab_video_info"[\s\S]*?(?=<div id="tab_share"|$)/) || [''])[0];
  const models = infoLinks(info, 'btn_model', 'models');
  const sites = infoLinks(info, 'btn_sponsor', 'sites');
  const networks = infoLinks(info, 'btn_sponsor_group', 'networks');
  const tags = infoLinks(info, 'btn_tag', 'categories').map((entry) => entry.name);

  let cover = structured.thumbnailUrl || '';
  const inline = html.match(/poster='([^']+\.(?:jpg|jpeg|webp|png)[^']*)'/i)
    || html.match(/data-src="([^"]+\.(?:jpg|jpeg|webp|png)[^"]*)"/i);
  if (inline) cover = decodeHtml(inline[1]);

  const sources = videoSources(html);
  if (sources.length === 0) throw new Error('WOWXXX 该视频没有可用播放地址');
  const selected = pickSource(sources);

  const durationText = isoDuration(structured.duration)
    || (html.match(/<span class="duration">([\s\S]{0,60}?)<\/span>/)
      ? clean((html.match(/<span class="duration">([\s\S]{0,60}?)<\/span>/))[1]).match(/\d{1,2}:\d{2}(?::\d{2})?/)?.[0] || ''
      : '');
  const uploadDate = String(structured.uploadDate || '').match(/\d{4}-\d{2}-\d{2}/);
  let views = '';
  const statistics = structured.interactionStatistic;
  if (Array.isArray(statistics)) {
    for (let i = 0; i < statistics.length; i++) {
      if (String(statistics[i].interactionType || '').indexOf('WatchAction') >= 0) {
        views = String(statistics[i].userInteractionCount || '');
        break;
      }
    }
  }

  const drama = {
    id: host.dramaId(slug),
    source: host.source,
    sourceId: slug,
    title,
    name: title,
    desc: truncate(structured.description || title, 512),
    intro: truncate(structured.description || title, 512),
    cover,
    coverUrl: cover,
    author: models.length > 0 ? models[0].name : (sites.length > 0 ? sites[0].name : 'WOWXXX'),
    authorId: models.length > 0 ? models[0].id : '',
    authorUrl: models.length > 0 ? SITE + LANG + '/models/' + encodeURIComponent(models[0].id) + '/' : '',
    actors: models.map((entry) => entry.name),
    onlineDate: uploadDate ? uploadDate[0] : '',
    durationText,
    tags,
    categoryName: tags.length > 0 ? tags[0] : '视频',
    channelName: 'WOWXXX',
    views,
    totalEpisode: 1,
    episodeCount: 1,
  };
  if (sites.length > 0) drama.maker = sites[0].name;
  if (networks.length > 0) drama.serial = networks[0].name;
  const meta = {};
  for (let i = 0; i < sources.length; i++) meta[sources[i].label] = sources[i].url;
  if (Object.keys(meta).length > 0) drama.meta = meta;

  const chapters = [{
    id: host.chapterId(slug, 'v1'),
    source: host.source,
    title: '正片',
    currentEpisode: 1,
    videoUrl: selected.url,
    pageUrl,
    referer: SITE + '/',
  }];
  return { drama, chapters };
}

function sourceIdOf(dramaId) {
  const value = trim(dramaId);
  const at = value.indexOf(':');
  return at >= 0 ? value.slice(at + 1) : value;
}

function resolveMedia(task) {
  const slug = unslug(sourceIdOf(task && task.dramaId));
  let address = trim((task && task.chapter && task.chapter.videoUrl) || '');
  // get_file 的 token 有时效（约 1 小时），每次播放重新取详情拿新鲜地址。
  if (slug !== '') {
    try {
      const fresh = detail(slug);
      if (fresh.chapters.length > 0 && fresh.chapters[0].videoUrl) {
        address = fresh.chapters[0].videoUrl;
      }
    } catch (error) {
      // 重新取详情失败时退回任务里带的地址，仍有机会播放。
    }
  }
  if (!/^https?:\/\//i.test(address)) throw new Error('WOWXXX 该视频没有可用地址，请刷新详情');
  const referer = trim((task && task.chapter && task.chapter.referer) || SITE + '/');
  const media = { url: address, referer, credentials: { referer, origin: SITE, userAgent: UA } };
  try {
    return host.prepareWebMedia(media, 'WOWXXX');
  } catch (error) {
    return media;
  }
}

module.exports = {
  categories,
  validCategory,
  catalogPage,
  search,
  author,
  detail,
  resolveMedia,
};
