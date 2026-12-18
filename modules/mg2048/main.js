// 2048 核基地 —— 纯接口站（Vue SPA），域名池频繁更换。
//
// 数据：/api/v1/posts（列表 · 分类 · 搜索）、/api/v1/posts/{id}（详情）
// 播放：posts 里的 videoUrl 指向 CDN 上的 **加密** m3u8，直接请求一律 403；
//       必须经 {decodeBase}?path=<相对路径> 换回带 auth_key 签名的真实播放列表，
//       列表里的 #EXT-X-KEY 指向 /api/resource-pool/m3u8/enc/key（16 字节 AES key）。
// 封面：服务端只加密前 100 字节（XOR 密钥 "2020-zq3-888"），图片本身会被打乱；
//       这里不自己解二进制，改走 /api/v1/image/proxy?path=&size=original 让服务端还原。
// 域名：API 基址在首页入口 chunk 的 baseURL 里，解码基址在懒加载的
//       videoPlayback-*.js 里 —— 两者都随机、会变，只能每次现取（缓存 30 分钟）。

const SITE = 'https://2048ai1.com';
const UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
const REFERER = SITE + '/';
const ENDPOINT_TTL = 30 * 60 * 1000;
const POST_TTL = 10 * 60 * 1000;
// 站点唯一的搜索接口是 /api/v1/search（实测 /posts?q= 只搜帖子、/videos?q= 完全忽略参数）。
// 返回项 contentType=video（单集，id 与 /videos/{id} 同域可直接播）或 drama（站点聚合剧，详情需登录）。

// 实测 2026-12-08：/api/v1/videos 游客可直接读（/api/v1/media 才需要登录）。
// AI 短剧走这里：categoryId=6「麻豆原创AI」、29「成人短剧」、27「每日更新」。
// 帖子仍走 /api/v1/posts；两者 id 会撞号，所以视频 sourceId 加前缀 v。
const CATEGORIES = [
  { id: 'latest', name: '最新', kind: 'post', categoryId: '' },
  { id: 'v6', name: '麻豆原创AI', kind: 'video', categoryId: '6' },
  { id: 'v29', name: '成人短剧', kind: 'video', categoryId: '29' },
  { id: 'v27', name: '每日更新', kind: 'video', categoryId: '27' },
  { id: '26', name: '每日吃瓜', kind: 'post', categoryId: '26' },
  { id: '3', name: '交友闲谈', kind: 'post', categoryId: '3' },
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

function request(path, referer, accept) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  let response = null;
  try {
    response = host.fetch({
      method: 'GET',
      url: url,
      headers: {
        'User-Agent': UA,
        Accept: accept || '*/*',
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
        Referer: referer || REFERER,
        Origin: SITE,
      },
      anyStatus: true,
      followRedirects: true,
      timeoutMs: 20000,
    });
  } catch (error) {
    throw new Error('2048 连接失败：' + String((error && error.message) || error));
  }
  const status = response.status || 0;
  if (status < 200 || status >= 300) {
    throw new Error('2048 返回 HTTP ' + status + '（' + url.slice(0, 110) + '）');
  }
  return { text: response.body || '', url: response.url || url };
}

// API 基址 + 解码基址。站点换域名后旧值会失效，所以带 TTL 且失败时清缓存重取。
function endpoints(force) {
  if (!force) {
    try {
      const cached = JSON.parse(host.cacheGet('ep') || 'null');
      if (cached && cached.api && cached.exp > Date.now()) return cached;
    } catch (_) {}
  }
  const home = request(SITE + '/media/').text;
  const bundlePath = (home.match(/\/assets\/index-[A-Za-z0-9_-]+\.js/) || [])[0];
  if (!bundlePath) throw new Error('2048 首页结构变化：找不到入口脚本');
  const bundle = request(SITE + bundlePath).text;
  const api = (bundle.match(/baseURL:"(https:\/\/[^"]+\/api\/v1)"/) || [])[1];
  if (!api) throw new Error('2048 接口地址解析失败：入口脚本里没有 baseURL');
  let decode = '';
  const chunk = (bundle.match(/"assets\/videoPlayback-[A-Za-z0-9_-]+\.js"/) || [])[0];
  if (chunk) {
    const player = request(SITE + '/' + chunk.replace(/"/g, '')).text;
    decode =
      (player.match(/(https:\/\/[^"]+\/api\/resource-pool\/m3u8\/decode\/by\/path)/) || [])[1] || '';
  }
  const found = { api: api, decode: decode, exp: Date.now() + ENDPOINT_TTL };
  host.cacheSet('ep', JSON.stringify(found));
  return found;
}

function api(path) {
  let data = null;
  try {
    data = JSON.parse(request(endpoints().api + path, REFERER, 'application/json').text);
  } catch (error) {
    // 域名池换掉时，旧基址通常直接 404/连接失败：强制重取一次再试。
    data = JSON.parse(request(endpoints(true).api + path, REFERER, 'application/json').text);
  }
  if (data && data.code && Number(data.code) !== 200) {
    throw new Error('2048 接口错误：' + (data.message || data.code));
  }
  return (data && data.data) || {};
}

function postOf(id, force) {
  const key = 'p:' + id;
  if (!force) {
    try {
      const cached = JSON.parse(host.cacheGet(key) || 'null');
      if (cached && cached.exp > Date.now()) return cached.data;
    } catch (_) {}
  }
  const data = api('/posts/' + encodeURIComponent(id));
  if (data && data.id) host.cacheSet(key, JSON.stringify({ data: data, exp: Date.now() + POST_TTL }));
  return data;
}

function videoOf(id, force) {
  const key = 'v:' + id;
  if (!force) {
    try {
      const cached = JSON.parse(host.cacheGet(key) || 'null');
      if (cached && cached.exp > Date.now()) return cached.data;
    } catch (_) {}
  }
  const data = api('/videos/' + encodeURIComponent(id));
  if (data && data.id) host.cacheSet(key, JSON.stringify({ data: data, exp: Date.now() + POST_TTL }));
  return data;
}

// 秒数转界面可读时长（铁律：字段必须叫 durationText）。
function durationOf(sec) {
  const n = Number(sec || 0);
  if (!n || n < 0) return '';
  const h = Math.floor(n / 3600);
  const m = Math.floor((n % 3600) / 60);
  const s = Math.floor(n % 60);
  const pad = function (x) { return x < 10 ? '0' + x : String(x); };
  return h > 0 ? h + ':' + pad(m) + ':' + pad(s) : m + ':' + pad(s);
}

// 封面：https://cdn/jhimage/xx/yy.jpg → {api}/image/proxy?path=jhimage/xx/yy.jpg
function coverOf(raw) {
  const match = String(raw || '').match(/^https?:\/\/[^/]+(\/.*)$/);
  if (!match) return '';
  const relative = match[1].replace(/^\//, '');
  try {
    return endpoints().api + '/image/proxy?path=' + encodeURIComponent(relative) + '&size=original';
  } catch (_) {
    return '';
  }
}

function mediaPath(raw) {
  const match = String(raw || '').match(/^https?:\/\/[^/]+(\/.*)$/);
  return match ? match[1].replace(/^\//, '') : String(raw || '');
}

function toDrama(item, isVideo) {
  const rawId = String(item.id || '');
  const sourceId = isVideo ? 'v' + rawId : rawId;
  const title = clean(item.title || '') || '2048 视频';
  const category = clean(item.categoryName || '');
  const published = String(item.publishedAt || '');
  const author = clean(item.authorName || '');
  const text = clean(item.content || item.description || '');
  return {
    id: host.dramaId(sourceId),
    source: host.source,
    sourceId: sourceId,
    title: title,
    name: title,
    desc: text.slice(0, 140),
    intro: text,
    cover: coverOf(item.coverUrl),
    totalEpisode: 1,
    episodeCount: 1,
    remark: category,
    tags: category ? [category] : [],
    onlineDate: /^\d{4}-\d{2}-\d{2}/.test(published) ? published.slice(0, 10) : '',
    serial: sourceId,
    durationText: isVideo ? durationOf(item.durationSec) : '',
    author: author,
  };
}

// 搜索结果项 → drama。/search 返回项自带 title/coverUrl/durationSec/publishedAt，
// 但缺 videoUrl/author，直接用这些字段构造，点进去时 detail 会再取详情补全。
function searchItemToDrama(item, contentType) {
  const id = String(item.id || '');
  const title = clean(item.title || '') || '2048 视频';
  const published = String(item.publishedAt || '');
  const prefix = contentType === 'drama' ? 'd' : 'v';
  const sourceId = prefix + id;
  const total = Number(item.episodeCount || 0);
  return {
    id: host.dramaId(sourceId),
    source: host.source,
    sourceId: sourceId,
    title: title,
    name: title,
    desc: '',
    intro: '',
    cover: coverOf(item.coverUrl),
    totalEpisode: total > 1 ? total : 1,
    episodeCount: total > 1 ? total : 1,
    remark: total > 1 ? '共' + total + '集' : '',
    tags: [],
    onlineDate: /^\d{4}-\d{2}-\d{2}/.test(published) ? published.slice(0, 10) : '',
    serial: sourceId,
    durationText: durationOf(item.durationSec),
    author: '',
  };
}

function categoryOf(category) {
  for (let i = 0; i < CATEGORIES.length; i++) {
    if (CATEGORIES[i].id === String(category)) return CATEGORIES[i];
  }
  return CATEGORIES[0];
}

// 按剧名在已建的各视频分类索引里找合并剧，返回其 s-token。
// 搜索命中的站点聚合剧（drama）用它落到可播的分集列表。
function findMergedByRoot(root) {
  const target = clean(root);
  if (!target) return '';
  for (let i = 0; i < CATEGORIES.length; i++) {
    const cat = CATEGORIES[i];
    if (cat.kind !== 'video' || !cat.categoryId) continue;
    const idx = readIndex(cat);
    const en = idx.byRoot[target];
    if (en && en.series && en.eps.length) return en.token;
  }
  return '';
}

// 剧名在索引里没有时，从视频列表前几页探测同名集，现建一个临时合并剧。
// 返回 { token, drama }，失败返回 null。
function probeMergedByRoot(root) {
  const target = clean(root);
  if (!target) return null;
  const eps = [];
  const near = [];
  // 站点聚合剧名与视频标题偶尔用字不同（如「极速进化」vs「急速进化」），
  // 精确匹配不到时用「仅差1个字」的近名兜底。
  function nearEqual(a, b) {
    if (a.length !== b.length || a.length < 3) return false;
    let diff = 0;
    for (let i = 0; i < a.length; i++) if (a.charAt(i) !== b.charAt(i)) { diff++; if (diff > 1) return false; }
    return diff === 1;
  }
  for (let p = 1; p <= 6; p++) {
    let data;
    try { data = api('/videos?page=' + p + '&categoryId=29'); } catch (_) { break; }
    const items = data.items || [];
    for (let i = 0; i < items.length; i++) {
      const info = seriesInfo(items[i].title);
      if (!info) continue;
      if (info.root === target) {
        eps.push({ id: String(items[i].id), ep: info.episode, title: '第' + info.episode + '集' });
      } else if (nearEqual(info.root, target)) {
        near.push({ id: String(items[i].id), ep: info.episode, title: '第' + info.episode + '集' });
      }
    }
    if (!items.length) break;
  }
  const use = eps.length ? eps : near;
  if (!use.length) return null;
  const seen = {};
  const uniq = [];
  for (let i = 0; i < use.length; i++) {
    if (!seen[use[i].ep]) { seen[use[i].ep] = 1; uniq.push(use[i]); }
  }
  uniq.sort(function (a, b) { return a.ep - b.ep; });
  let maxId = 0;
  for (let i = 0; i < uniq.length; i++) if (Number(uniq[i].id) > maxId) maxId = Number(uniq[i].id);
  const token = 's' + String(maxId);
  saveSeries(token, uniq);
  return { token: token, eps: uniq };
}

// 站点把每集当独立视频发、共用一张海报，按剧名合并成一条。
// 实测标题格式极杂（1736 条里 1100+ 条分集）：
//   「急速进化：第3集」「少妇白洁EP7」「金麟岂是池中物：第三十一集」
//   「妈妈陪儿子高考（第18集）丹丹对不起」「《与爱同行》第2集 副标题」
//   「冥渊圣女：第2集.」「在仙侠世界开妓院：EP8」……
// 统一策略：截取集数标记之前的文本当剧名，清掉分隔符/书名号/括号，
// 集数支持阿拉伯数字与中文数字；剧名归一化后同名剧自动归到一起。
function cn2num(s) {
  if (/^\d+$/.test(s)) return Number(s);
  const map = {
    零: 0, 〇: 0, 一: 1, 二: 2, 两: 2, 三: 3, 四: 4,
    五: 5, 六: 6, 七: 7, 八: 8, 九: 9,
  };
  let total = 0;
  let num = 0;
  for (let i = 0; i < s.length; i++) {
    const ch = s.charAt(i);
    if (Object.prototype.hasOwnProperty.call(map, ch)) num = map[ch];
    else if (ch === '十') { total += (num || 1) * 10; num = 0; }
    else if (ch === '百') { total += (num || 1) * 100; num = 0; }
    else if (ch === '千') { total += (num || 1) * 1000; num = 0; }
  }
  return total + num;
}

function seriesInfo(title) {
  const t = clean(title);
  if (!t) return null;
  // 按优先级匹配各种集数标记；m.index 之前的文本即剧名。
  // 1) 第N集 / 第X集（中文）  2) EP/PE 数字  3) 末尾空格+1~2位数字（剧名+集号）
  let m = t.match(/(第\s*(\d+|[零〇一二两三四五六七八九十百千]+)\s*集)/i);
  let numStr = '';
  if (m) numStr = m[2];
  else {
    m = t.match(/(?:EP|PE)\s*(\d+)/i);
    if (m) numStr = m[1];
    else {
      m = t.match(/[\s：:]\s*(\d{1,2})\s*$/);
      if (m) numStr = m[1];
    }
  }
  if (!m) return null;
  const episode = cn2num(numStr);
  if (!episode || episode > 500) return null;
  let root = t.slice(0, m.index);
  // 剧名尾部：分隔符、括号、书名号（含结尾的 》、】）、点、空白全清掉
  root = root.replace(/[（(【《\[\s：:；;—\-–.、,，》】)\]]+$/g, '').trim();
  root = root.replace(/^[（(【《\[\s》】)\]]+/, '').trim();
  if (!root || root.length < 2) return null;
  return { root: root, episode: episode };
}

function seriesCacheKey(token) {
  return 'series:' + token;
}

function saveSeries(token, eps) {
  try { host.cacheSet(seriesCacheKey(token), JSON.stringify(eps)); } catch (_) {}
}

function readSeries(token) {
  try {
    const cached = JSON.parse(host.cacheGet(seriesCacheKey(token)) || 'null');
    if (cached && cached.length) return cached;
  } catch (_) {}
  return null;
}

// 跨页剧集索引：站点一页 20 条，一部剧可能跨 2~5 页，且站点按时间倒序不断加新集。
// 首次进入分类时预抓若干页，按剧名聚合成「剧」，之后所有页都从索引里取，
// 这样「少妇白洁」第 28~37 集（第2页）和第 21~27、38~41 集（第3页）会归到同一部。
// 上限 200 页覆盖当前最大分类（每日更新 120 页），留足余量；缓存 15 分钟让新剧尽快进索引。
// 真超过 200 页时翻页走原始页兜底，不空白（那部分无法跨页合并，但内容不丢）。
const INDEX_TTL = 15 * 60 * 1000;
const INDEX_MAX_PAGES = 200;
const PAGE_SIZE = 20;

function indexKey(cat) { return 'sidx:' + cat.id; }

const INDEX_VER = 3;

function readIndex(cat) {
  try {
    const v = JSON.parse(host.cacheGet(indexKey(cat)) || 'null');
    if (v && v.v === INDEX_VER && v.exp > Date.now() && Array.isArray(v.order)) return v;
  } catch (_) {}
  return { v: INDEX_VER, exp: Date.now() + INDEX_TTL, pages: 0, totalPages: 1, order: [], byRoot: {} };
}

function saveIndex(cat, idx) {
  try { host.cacheSet(indexKey(cat), JSON.stringify(idx)); } catch (_) {}
}

// 详情展示需要的精简字段（避免索引里塞整个 item）
function brief(item) {
  return {
    id: item.id, title: item.title, content: item.content || item.description,
    coverUrl: item.coverUrl, publishedAt: item.publishedAt,
    authorName: item.authorName, categoryName: item.categoryName,
    durationSec: item.durationSec,
  };
}

function absorbPage(idx, items) {
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const id = String(item.id);
    const info = seriesInfo(item.title);
    if (info) {
      let en = idx.byRoot[info.root];
      if (!en) {
        en = { root: info.root, token: 's' + id, baseId: id, base: brief(item), eps: [], series: true };
        idx.byRoot[info.root] = en;
        idx.order.push(info.root);
      }
      if (Number(id) > Number(en.token.slice(1))) {
        en.token = 's' + id;  // 代表用最大 id
      }
      // 同一集可能有多个标题版本（「第1集」和「第一集」），按集号去重，
      // 保留 id 最大的那条，避免章节列表出现重复集。
      const existing = en.eps.find(function (e) { return e.ep === info.episode; });
      if (!existing) {
        en.eps.push({ id: id, ep: info.episode, title: '第' + info.episode + '集' });
      } else if (Number(id) > Number(existing.id)) {
        existing.id = id;
      }
      if (info.episode === 1) en.base = brief(item);
    } else {
      const key = '#' + id;
      if (!idx.byRoot[key]) {
        idx.byRoot[key] = { root: key, token: 'v' + id, baseId: id, base: brief(item), eps: [], series: false };
        idx.order.push(key);
      }
    }
  }
}

function ensureIndex(cat, need) {
  const idx = readIndex(cat);
  let guard = 0;
  while (idx.order.length < need && idx.pages < INDEX_MAX_PAGES && idx.pages < idx.totalPages && guard++ < INDEX_MAX_PAGES) {
    idx.pages++;
    const data = api('/videos?page=' + idx.pages + '&categoryId=' + cat.categoryId);
    const items = data.items || [];
    idx.totalPages = Number(data.totalPages || idx.pages);
    absorbPage(idx, items);
    if (!items.length) break;
  }
  // 每部剧的完整集列表单独存，供 detail 使用（跨页集都在这里）
  for (let i = 0; i < idx.order.length; i++) {
    const en = idx.byRoot[idx.order[i]];
    if (en.series && en.eps.length > 1) saveSeries(en.token, en.eps);
  }
  saveIndex(cat, idx);
  return idx;
}

function entryDrama(en) {
  if (!en.series || en.eps.length < 2) return toDrama(en.base, true);
  const eps = en.eps.slice().sort(function (a, b) { return a.ep - b.ep; });
  const drama = toDrama(en.base, true);
  drama.sourceId = en.token;
  drama.id = host.dramaId(en.token);
  drama.title = en.root;
  drama.name = en.root;
  drama.serial = en.token;
  drama.remark = en.root;
  drama.totalEpisode = eps.length;
  drama.episodeCount = eps.length;
  return drama;
}

// 页内合并（搜索用，不建索引）
function mergeSeries(rawItems) {
  const slots = [];
  const map = {};
  for (let i = 0; i < rawItems.length; i++) {
    const item = rawItems[i];
    const info = seriesInfo(item.title);
    if (!info) {
      slots.push({ drama: toDrama(item, true) });
      continue;
    }
    if (!map[info.root]) {
      const slot = { root: info.root, list: [] };
      map[info.root] = slot;
      slots.push(slot);
    }
    map[info.root].list.push({ item: item, episode: info.episode });
  }
  const items = [];
  for (let i = 0; i < slots.length; i++) {
    const slot = slots[i];
    if (slot.drama) { items.push(slot.drama); continue; }
    const list = slot.list.sort(function (a, b) { return a.episode - b.episode; });
    const base = list[0].item;
    const rep = list[list.length - 1].item;
    const eps = [];
    const byEp = {};
    for (let i = 0; i < list.length; i++) {
      const x = list[i];
      if (!byEp[x.episode]) {
        byEp[x.episode] = { id: String(x.item.id), ep: x.episode, title: '第' + x.episode + '集' };
        eps.push(byEp[x.episode]);
      } else if (Number(x.item.id) > Number(byEp[x.episode].id)) {
        byEp[x.episode].id = String(x.item.id);
      }
    }
    if (eps.length === 1) { items.push(toDrama(base, true)); continue; }
    const token = 's' + String(rep.id);
    saveSeries(token, eps);
    const drama = toDrama(base, true);
    drama.sourceId = token;
    drama.id = host.dramaId(token);
    drama.title = slot.root;
    drama.name = slot.root;
    drama.serial = token;
    drama.remark = slot.root;
    drama.totalEpisode = eps.length;
    drama.episodeCount = eps.length;
    items.push(drama);
  }
  return items;
}

// 深链（收藏/历史）进来时缓存可能不在：按代表 id 探测相邻视频，收集同剧集。
function probeSeries(repId, root) {
  const center = Number(repId);
  const found = {};
  const collect = function (id) {
    if (!(id > 0)) return;
    try {
      const v = videoOf(String(id));
      const info = seriesInfo(v.title);
      if (info && info.root === root && info.episode) {
        const key = 'ep' + info.episode;
        const prev = found[key];
        if (!prev || id > Number(prev.id)) {
          found[key] = { id: String(id), ep: info.episode, title: '第' + info.episode + '集' };
        }
      }
    } catch (_) {}
  };
  collect(center);
  for (let d = 1; d <= 18; d++) collect(center - d);
  for (let d = 1; d <= 5; d++) collect(center + d);
  const eps = [];
  for (const k in found) eps.push(found[k]);
  eps.sort(function (a, b) { return a.ep - b.ep; });
  if (eps.length) saveSeries('s' + String(center), eps);
  return eps;
}

// 合并剧（s-token）的详情：按剧名展开所有集。detail 与搜索共用。
function detailOfMerged(token) {
  const repId = token.slice(1);
  const data = videoOf(repId);
  const found = seriesInfo(data.title);
  const root = found ? found.root : clean(data.title);
  const eps = (readSeries(token) || probeSeries(repId, root)).slice()
    .sort(function (a, b) { return a.ep - b.ep; });
  const first = eps.length ? videoOf(eps[0].id) : data;
  const drama = toDrama(first, true);
  const chapters = eps.map(function (e) {
    return {
      id: host.chapterId('v' + e.id, String(e.ep)),
      source: host.source,
      title: e.title,
      currentEpisode: e.ep,
      pageUrl: SITE + '/media/posts/' + encodeURIComponent(e.id),
    };
  });
  drama.title = root;
  drama.name = root;
  drama.serial = token;
  drama.totalEpisode = chapters.length;
  drama.episodeCount = chapters.length;
  drama.sourceId = token;
  drama.id = host.dramaId(token);
  return { drama: drama, chapters: chapters };
}

function pageOf(page, category, query) {
  const current = Math.max(1, Number(page || 1));
  const cat = categoryOf(category);
  const isVideo = cat.kind === 'video';
  const params = ['page=' + current];
  if (cat.categoryId) params.push('categoryId=' + cat.categoryId);
  if (query != null && String(query).trim() !== '') {
    params.push('q=' + encodeURIComponent(String(query).trim()));
  }
  // 短剧分类：跨页建索引，按剧分页（每页 20 部剧）
  if (isVideo && cat.categoryId && query == null) {
    const idx = ensureIndex(cat, current * PAGE_SIZE);
    const start = (current - 1) * PAGE_SIZE;
    const order = idx.order.slice(start, start + PAGE_SIZE);
    const items = order.map(function (root) { return entryDrama(idx.byRoot[root]); });
    // 站点视频页已全部抓进索引，但用户翻过了头：正常结束，不兜底（否则会重复）。
    if (!items.length && idx.pages >= idx.totalPages) {
      return { items: [], hasMore: false };
    }
    // 站点超过 200 页上限、还有视频页没进索引：退回原始页做页内合并，
    // 这部分无法跨页聚合，但保证内容不丢、不空白。
    if (!items.length) {
      const data = api('/videos?page=' + current + '&categoryId=' + cat.categoryId);
      const raw = data.items || [];
      return {
        items: mergeSeries(raw),
        hasMore: raw.length > 0 && current < Number(data.totalPages || 1),
      };
    }
    // 索引抓到上限但站点还有页时仍允许往后翻（下一页会走上面的兜底分支），
    // 避免卡在索引最后一页翻不动。
    const more = idx.order.length > start + PAGE_SIZE || idx.pages < idx.totalPages;
    return { items: items, hasMore: items.length > 0 && more };
  }
  const data = api((isVideo ? '/videos?' : '/posts?') + params.join('&'));
  const rawItems = data.items || [];
  const items = isVideo ? mergeSeries(rawItems) : rawItems.map(function (item) { return toDrama(item, false); });
  const totalPages = Number(data.totalPages || 1);
  return { items: items, hasMore: rawItems.length > 0 && current < totalPages };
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
    return pageOf(page, category, null);
  },

  search(page, query) {
    const keyword = clean(query || '');
    if (keyword === '') return { items: [], hasMore: false };
    try {
      const current = Math.max(1, Number(page || 1));
      const size = 20;
      // /search 是站点唯一真正生效的搜索接口：同时覆盖短剧(video)与聚合剧(drama)。
      // 实测 /posts?q= 只搜帖子、/videos?q= 完全忽略参数，所以必须走这里。
      const data = api('/search?page=' + current + '&size=' + size + '&q=' + encodeURIComponent(keyword));
      const raw = data.items || data.content || data.list || [];
      const items = [];
      const seen = {};
      for (let i = 0; i < raw.length; i++) {
        const item = raw[i];
        if ((item.contentType || '') === 'drama') {
          // 站点聚合剧：详情接口要登录。用剧名落到我们自己的可播合并剧。
          const root = clean(item.title || '').replace(/^2048[^-\s]*\s*[-—]\s*/, '');
          const token = findMergedByRoot(root) || (probeMergedByRoot(root) || {}).token;
          if (token) {
            const merged = detailOfMerged(token);
            if (merged && merged.drama) {
              if (!seen[merged.drama.sourceId]) {
                seen[merged.drama.sourceId] = 1;
                items.push(merged.drama);
              }
              continue;
            }
          }
          // 落不到可播合并剧的聚合剧（站点剧名与视频标题用字不一致等）直接跳过，
          // 避免返回点进去播不了的坏条目。
          continue;
        }
        const drama = searchItemToDrama(item, 'video');
        if (!seen[drama.sourceId]) { seen[drama.sourceId] = 1; items.push(drama); }
      }
      const total = Number(data.total || 0);
      const hasMore = total > current * size && items.length > 0;
      return { items: items, hasMore: hasMore };
    } catch (error) {
      return {
        items: [],
        hasMore: false,
        warning: '搜索失败：' + String((error && error.message) || error),
      };
    }
  },

  detail(sourceId) {
    const token = String(sourceId || '').split(':').pop();
    if (/^s\d+$/.test(token)) return detailOfMerged(token);
    const isVideo = /^v\d+$/.test(token);
    const id = isVideo ? token.slice(1) : token;
    if (!id) throw new Error('2048 缺少帖子编号');
    const data = isVideo ? videoOf(id) : postOf(id);
    const drama = toDrama(data, isVideo);
    return {
      drama: drama,
      chapters: [
        {
          id: host.chapterId(token, '1'),
          source: host.source,
          title: '正片',
          currentEpisode: 1,
          pageUrl: SITE + '/media/posts/' + encodeURIComponent(id),
        },
      ],
    };
  },

  resolveMedia(task) {
    const chapter = task.chapter || {};
    const raw = String(chapter.id || task.dramaId || task.sourceId || '');
    const parts = raw.split(':');
    const token = (parts.length >= 2 ? parts[1] : raw).trim();
    const isVideo = /^v\d+$/.test(token);
    const id = isVideo ? token.slice(1) : token;
    if (!id) throw new Error('2048 缺少帖子编号');
    const data = isVideo ? videoOf(id) : postOf(id);
    const video = String(data.videoUrl || '');
    if (video === '') throw new Error('这条帖子没有视频');
    const found = endpoints();
    if (!found.decode) throw new Error('2048 解码地址未找到（播放器脚本结构可能变了）');
    const url = found.decode + '?path=' + encodeURIComponent(mediaPath(video));
    // decode 返回的是标准 m3u8（含 #EXT-X-KEY 与已签名的 .ts），
    // 交给本地代理去取；分片与 key 都不需要额外 header。
    return { url: url, referer: REFERER, quality: 1080 };
  },
};
