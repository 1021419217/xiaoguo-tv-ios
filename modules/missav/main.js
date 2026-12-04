const siteBaseUrl = "https://missav.live";
const userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36";
const channel = "MissAV";

const slugPattern = /^[a-z0-9][a-z0-9._-]{0,127}$/;
const cardPattern = /\/(?:dm[0-9]+\/)?cn\/([a-z0-9][a-z0-9._-]{0,127})\/?$/;
const genrePattern = /\/(?:dm[0-9]+\/)?cn\/genres\/([^/?#]+)\/?$/;
const pagePattern = /[?&]page=([0-9]{1,7})/;
// 女优页 /cn/actresses/{名字} 与片商页 /cn/makers/{名字}；
// 注意导航里的 /cn/actresses（女优一览）没有名字段，不会误匹配。
const actressPattern = /\/(?:dm[0-9]+\/)?cn\/actresses\/([^/?#]+)\/?$/;
const makerPattern = /\/(?:dm[0-9]+\/)?cn\/makers\/([^/?#]+)\/?$/;
// 播放地址挂在「任意 CDN 域 / UUID / playlist.m3u8（或 NNNp/）」下。站点会更换 CDN 域名，
// 写死 surrit.com 后在换域当天就整站解析失败（「未解析到播放地址」），所以按结构匹配，
// 命中多条时再优先挑 surrit.com 主域。
const videoUrlPattern =
  /(https?:\/\/[a-z0-9.-]+)\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\/(?:playlist\.m3u8|\d{3,4}p\/)/i;
const packedPattern = /eval\(function\(p,a,c,k,e,d\)\{.*?\}\('((?:[^'\\]|\\.)*)',([0-9]+),([0-9]+),'((?:[^'\\]|\\.)*)'\.split\('\|'\)/gs;

function truncate(text, limit) {
  const trimmed = text.trim();
  const characters = Array.from(trimmed);
  return characters.length <= limit ? trimmed : characters.slice(0, limit).join("") + "...";
}

function firstNonEmpty(...values) {
  for (const value of values) {
    if (typeof value === "string" && value.trim() !== "") {
      return value.trim();
    }
  }
  return "";
}

function pad2(value) {
  return value < 10 ? "0" + value : String(value);
}

function normalizeDate(text) {
  const matches = String(text).trim().match(/\d{4}-\d{1,2}-\d{1,2}/g) || [];
  for (const match of matches) {
    const [year, month, day] = match.split("-").map((part) => parseInt(part, 10));
    if (year >= 2000 && year <= 2100 && month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return year + "-" + pad2(month) + "-" + pad2(day);
    }
  }
  return "";
}

function validDate(date) {
  const [year, month, day] = date.split("-").map((part) => parseInt(part, 10));
  const parsed = new Date(Date.UTC(year, month - 1, day));
  return parsed.getUTCFullYear() === year && parsed.getUTCMonth() === month - 1 && parsed.getUTCDate() === day;
}

function releaseDate(value) {
  value = String(value || "").trim();
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/i.test(value)) {
    const stamp = Date.parse(value.replace(/(\.\d{3})\d+/, "$1"));
    if (!isNaN(stamp)) {
      const date = new Date(stamp + 8 * 3600 * 1000);
      value = date.getUTCFullYear() + "-" + pad2(date.getUTCMonth() + 1) + "-" + pad2(date.getUTCDate());
    }
  }
  const date = normalizeDate(value);
  return date !== "" && validDate(date) ? date : "";
}

function parseAddress(raw) {
  try {
    return host.parseUrl(raw);
  } catch (error) {
    return null;
  }
}

function htmlUnescape(text) {
  const named = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: "\u00a0" };
  return text.replace(/&(#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/g, (entity, body) => {
    if (body[0] === "#") {
      const code = body[1] === "x" || body[1] === "X" ? parseInt(body.slice(2), 16) : parseInt(body.slice(1), 10);
      return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : entity;
    }
    return Object.prototype.hasOwnProperty.call(named, body) ? named[body] : entity;
  });
}

function resolveUrl(base, ref) {
  ref = htmlUnescape(String(ref || "")).trim();
  if (ref === "") {
    return "";
  }
  ref = ref.replace(/\\\//g, "/");
  if (ref.startsWith("//")) {
    return "https:" + ref;
  }
  const parsed = parseAddress(ref);
  if (!parsed) {
    return ref;
  }
  let resolved = parsed.href;
  if (parsed.scheme === "") {
    try {
      resolved = host.resolveUrl(base, ref);
    } catch (error) {
      return ref;
    }
  }
  return resolved.replace(/^http:/, "https:");
}

function pathEscape(text) {
  const kept = { "%24": "$", "%26": "&", "%2B": "+", "%2C": ",", "%3A": ":", "%3B": ";", "%3D": "=", "%40": "@" };
  return encodeURIComponent(text)
    .replace(/[!'()*]/g, (character) => "%" + character.charCodeAt(0).toString(16).toUpperCase())
    .replace(/%(?:24|26|2B|2C|3A|3B|3D|40)/g, (escaped) => kept[escaped]);
}

function htmlTree(body) {
  if (body.length > 4 << 20) {
    throw new Error("站源页面过大");
  }
  const root = host.parseHtml(body);
  const pending = [root];
  while (pending.length > 0) {
    const node = pending.pop();
    for (const child of node.children || []) {
      child.parent = node;
      pending.push(child);
    }
  }
  return root;
}

function htmlNodes(root, match) {
  const found = [];
  if (!root) {
    return found;
  }
  const pending = [root];
  while (pending.length > 0) {
    const node = pending.pop();
    if (match(node)) {
      found.push(node);
    }
    const children = node.children || [];
    for (let index = children.length - 1; index >= 0; index--) {
      pending.push(children[index]);
    }
  }
  return found;
}

function htmlAttr(node, name) {
  return node && node.attrs && typeof node.attrs[name] === "string" ? node.attrs[name] : "";
}

function htmlClass(node, name) {
  return htmlAttr(node, "class").split(/\s+/).includes(name);
}

function htmlFirstClass(root, name) {
  return htmlNodes(root, (node) => htmlClass(node, name))[0] || null;
}

function htmlText(root) {
  const parts = [];
  for (const node of htmlNodes(root, (node) => node.tag === undefined && typeof node.text === "string")) {
    if (node.parent && (node.parent.tag === "script" || node.parent.tag === "style")) {
      continue;
    }
    parts.push(node.text);
  }
  return parts.join(" ").split(/\s+/).filter((part) => part !== "").join(" ");
}

function tagged(...names) {
  return (node) => names.includes(node.tag);
}

function validCategory(category) {
  if (category === "") {
    return true;
  }
  return category.length <= 96 && !/[/\\?#\x00\r\n]/.test(category);
}

function coverAddress(raw) {
  raw = String(raw || "").trim();
  if (raw === "" || raw.startsWith("data:")) {
    return "";
  }
  const parsed = parseAddress(resolveUrl(siteBaseUrl + "/", raw));
  if (!parsed || (parsed.scheme !== "https" && parsed.scheme !== "http") || parsed.hostname === "" || parsed.userInfo) {
    return "";
  }
  return parsed.href;
}

function pathMatch(href, pattern) {
  const parsed = parseAddress(String(href || "").trim());
  if (!parsed) {
    return "";
  }
  const match = parsed.path.match(pattern);
  return match ? match[1] : "";
}

function cardSlug(href) {
  return pathMatch(href, cardPattern);
}

function genreSlug(href) {
  return pathMatch(href, genrePattern).trim();
}

function metadataOf(document) {
  const metadata = {};
  for (const node of htmlNodes(document, tagged("meta"))) {
    const key = firstNonEmpty(htmlAttr(node, "property"), htmlAttr(node, "name"));
    const value = htmlAttr(node, "content").trim();
    if (key !== "" && value !== "" && !metadata[key]) {
      metadata[key] = value;
    }
  }
  return metadata;
}

function heading(document) {
  for (const node of htmlNodes(document, tagged("h1"))) {
    const text = htmlText(node);
    if (text !== "") {
      return text;
    }
  }
  return "";
}

function poster(document) {
  for (const node of htmlNodes(document, tagged("video"))) {
    const value = htmlAttr(node, "data-poster");
    if (value !== "") {
      return value;
    }
  }
  return "";
}

function cardImage(card) {
  let fallback = null;
  for (const image of htmlNodes(card, tagged("img"))) {
    const source = htmlAttr(image, "data-src");
    if (source !== "" && !source.startsWith("data:")) {
      return image;
    }
    if (fallback === null) {
      const plain = htmlAttr(image, "src");
      if (plain !== "" && !plain.startsWith("data:")) {
        fallback = image;
      }
    }
  }
  return fallback;
}

// 一本道厂牌页里同一部片会被站点列两次：一次用 pondo-092426_001，一次用裸编号
// 092426_001，封面和时长完全一样。按去掉厂牌前缀后的编号归一化去重，只合并这类
// 明确重复，其他厂牌/编号不受影响。
function cardDedupeKey(slug) {
  return slug.startsWith("pondo-") ? slug.slice("pondo-".length) : slug;
}

function parseCards(document) {
  const cards = htmlNodes(document, (node) => node.tag === "div" && htmlClass(node, "thumbnail") && htmlClass(node, "group"));
  const items = [];
  const seen = new Set();
  for (const card of cards) {
    if (items.length >= 500) {
      break;
    }
    let slug = "";
    for (const anchor of htmlNodes(card, tagged("a"))) {
      slug = cardSlug(htmlAttr(anchor, "href"));
      if (slug !== "") {
        break;
      }
    }
    const dedupeKey = cardDedupeKey(slug);
    if (slug === "" || seen.has(dedupeKey)) {
      continue;
    }
    const image = cardImage(card);
    let title = htmlText(htmlFirstClass(card, "my-2"));
    if (title === "" && image !== null) {
      title = htmlAttr(image, "alt").trim();
    }
    if (title === "") {
      title = slug.toUpperCase();
    }
    const cover = image === null ? "" : coverAddress(firstNonEmpty(htmlAttr(image, "data-src"), htmlAttr(image, "src")));
    // 卡片右下角的时长角标（2:15:53）。列表里没有清晰度/集数，所以 badge 留空，
    // 只把时长交给 durationText，由封面组件显示在右下角。
    const duration = htmlNodes(
      card,
      (node) => node.tag === "span" && htmlClass(node, "absolute") && htmlClass(node, "bottom-1") && htmlClass(node, "right-1"),
    )[0];
    seen.add(dedupeKey);
    items.push({
      id: host.dramaId(slug),
      source: host.source,
      sourceId: slug,
      title: truncate(title, 512),
      name: truncate(title, 512),
      cover,
      coverUrl: cover,
      channelName: channel,
      categoryName: "视频",
      durationText: truncate(duration ? htmlText(duration) : "", 12),
      remark: truncate(duration ? htmlText(duration) : "", 12),
    });
  }
  return items;
}

function hasMorePages(document, page) {
  let maxPage = 0;
  for (const anchor of htmlNodes(document, tagged("a"))) {
    const match = htmlAttr(anchor, "href").match(pagePattern);
    if (match) {
      maxPage = Math.max(maxPage, parseInt(match[1], 10));
    }
  }
  return maxPage > page;
}

function actressSlug(href) {
  return pathMatch(href, actressPattern);
}

function makerSlug(href) {
  return pathMatch(href, makerPattern);
}

/// 详情页里的女优名（界面上是 <a href="…/cn/actresses/花守夏歩">花守夏歩</a>）
/// /cn/actresses/ 下有排行、总览这类非具体女优的页面，要跳过
const ACTRESS_RESERVED = ["ranking", "new", "popular", "all", "tags", "debut"];

function actressesOf(document) {
  const out = [];
  let leadPath = "";
  for (const anchor of htmlNodes(document, tagged("a"))) {
    const href = htmlAttr(anchor, "href");
    const slug = actressSlug(href);
    if (slug === "" || ACTRESS_RESERVED.indexOf(slug.toLowerCase()) >= 0) continue;
    // 站点把名字写成「花守夏步 (花守夏歩)」（简体 + 繁体），只留主名
    let text = htmlText(anchor).replace(/\s*\([^)]*\)\s*$/, "").trim();
    if (text === "" || out.indexOf(text) >= 0 || Array.from(text).length > 48) continue;
    out.push(text);
    if (leadPath === "") leadPath = href;
    if (out.length >= 8) break;
  }
  return { names: out, leadPath: leadPath };
}

/// 片商（发行商）名，取第一个
function makerOf(document) {
  for (const anchor of htmlNodes(document, tagged("a"))) {
    if (makerSlug(htmlAttr(anchor, "href")) === "") continue;
    const text = htmlText(anchor);
    if (text !== "" && Array.from(text).length <= 48) return text;
  }
  return "";
}

function tagsOf(document) {
  const tags = [];
  for (const anchor of htmlNodes(document, tagged("a"))) {
    if (genreSlug(htmlAttr(anchor, "href")) === "") {
      continue;
    }
    const text = htmlText(anchor);
    if (text === "" || tags.includes(text) || Array.from(text).length > 48) {
      continue;
    }
    tags.push(text);
    if (tags.length >= 16) {
      break;
    }
  }
  return tags;
}

function digit(value) {
  if (value > 35) {
    return String.fromCharCode(value + 29);
  }
  if (value < 10) {
    return String.fromCharCode(48 + value);
  }
  return String.fromCharCode(97 + value - 10);
}

function symbol(index, radix) {
  return index < radix ? digit(index) : symbol(Math.floor(index / radix), radix) + digit(index % radix);
}

function unpack(match) {
  const radix = parseInt(match[2], 10);
  const count = parseInt(match[3], 10);
  if (!(radix >= 2 && radix <= 64) || !(count >= 1 && count <= 1024)) {
    return "";
  }
  let payload = match[1].replace(/\\'/g, "'").replace(/\\\\/g, "\\");
  const words = match[4].split("|");
  for (let index = count - 1; index >= 0; index--) {
    if (index >= words.length || words[index] === "") {
      continue;
    }
    const pattern = new RegExp("\\b" + symbol(index, radix) + "\\b", "g");
    payload = payload.replace(pattern, () => words[index]);
  }
  return payload;
}

function mediaAddress(body) {
  const found = [];
  const collect = (text) => {
    const scan = new RegExp(videoUrlPattern.source, "gi");
    let match = scan.exec(String(text || ""));
    while (match !== null) {
      found.push(match[1] + "/" + match[2].toLowerCase() + "/playlist.m3u8");
      match = scan.exec(String(text || ""));
    }
  };
  for (const match of body.matchAll(packedPattern)) {
    collect(unpack(match));
  }
  collect(body);
  if (found.length === 0) {
    return "";
  }
  const main = found.find((address) => /^https?:\/\/surrit\.com\//i.test(address));
  return main || found[0];
}

// 无码厂牌是站点导航「观看日本 AV → 无码影片」下的独立入口，路径是 /cn/{slug}，
// 不在 /cn/genres 里，所以 categories() 抓不到。逐个 curl 验证过：每个都是
// HTTP 200 + 12 张真实卡片、?page=1/2 内容不重叠、卡片 slug 符合 slugPattern。
// id 用厂牌 slug（全是小写字母数字，不与 genres 的中文 slug 冲突）。
const UNCENSORED_SITES = [
  // 「无码流出」(uncensored-leak) 已由 manifest 里的同名榜单提供，且榜单和
  // 分类在首页是同一排 tab；再加一个同名分类会出现两个入口，故不重复添加。
  { id: "fc2", name: "FC2" },
  { id: "heyzo", name: "HEYZO" },
  { id: "tokyohot", name: "东京热" },
  { id: "1pondo", name: "一本道" },
  { id: "caribbeancom", name: "Caribbeancom" },
  { id: "caribbeancompr", name: "Caribbeancompr" },
  { id: "10musume", name: "10musume" },
  { id: "pacopacomama", name: "pacopacomama" },
  { id: "gachinco", name: "Gachinco" },
  { id: "xxxav", name: "XXX-AV" },
  { id: "marriedslash", name: "人妻斩" },
  { id: "naughty4610", name: "顽皮 4610" },
  { id: "naughty0930", name: "顽皮 0930" },
];

const UNCENSORED_IDS = new Set(UNCENSORED_SITES.map((entry) => entry.id));

// 预拉 master 并解析各档位：模块侧一次性拿到 1080/720/480 的具体地址，
// 播放器不用再为了「选档」多跑一次请求，卡了也能直接切档位。
function playlistLevels(master, referer) {
  let playlist = "";
  let base = master;
  try {
    const result = host.fetchPlaylist({ url: master, referer: referer });
    if (result) {
      playlist = result.playlist ? String(result.playlist) : "";
      if (result.url) {
        base = String(result.url);
      }
    }
  } catch (_) {
    playlist = "";
  }
  if (playlist.indexOf("#EXTM3U") < 0) {
    return [];
  }
  const levels = [];
  let quality = 0;
  for (const raw of playlist.replace(/\r/g, "").split("\n")) {
    const line = raw.trim();
    if (line.indexOf("#EXT-X-STREAM-INF:") === 0) {
      const resolution = line.match(/RESOLUTION=\d+x(\d+)/);
      quality = resolution ? Number(resolution[1]) : 0;
      continue;
    }
    if (line === "" || line.charAt(0) === "#") {
      continue;
    }
    let url = "";
    try {
      url = host.resolveUrl(base, line);
    } catch (_) {
      url = "";
    }
    if (url !== "") {
      levels.push({ url: url, quality: quality });
    }
    quality = 0;
  }
  levels.sort((left, right) => right.quality - left.quality);
  return levels;
}

function fetchDocument(address) {
  return htmlTree(host.fetchText({ url: address, referer: siteBaseUrl + "/", userAgent }).body);
}

/// App 点「作者/女优」时调用：女优作品页 /cn/actresses/{名字}，支持 ?page=N
function authorPage(authorId, authorName, page) {
  const name = String(authorName || authorId || "").trim();
  if (name === "" || name.length > 64) {
    return { items: [], hasMore: false, warning: "该女优没有可访问的作品页" };
  }
  const p = Number(page || 1) < 1 ? 1 : Number(page || 1);
  const address = siteBaseUrl + "/cn/actresses/" + pathEscape(name) + "?page=" + p;
  const document = fetchDocument(address);
  const items = parseCards(document);
  return { items: items, hasMore: hasMorePages(document, p) };
}

function fetchCatalogPage(page, category, query) {
  if (page < 1 || page > 1000000 || query.length > 256 || !validCategory(category)) {
    throw new Error("MissAV 目录查询参数无效");
  }
  let address = siteBaseUrl + "/cn/new";
  if (query !== "") {
    address = siteBaseUrl + "/cn/search/" + pathEscape(query);
  } else if (UNCENSORED_IDS.has(category)) {
    // 无码厂牌是独立路径 /cn/{slug}，不是 /cn/genres/{slug}。
    address = siteBaseUrl + "/cn/" + pathEscape(category);
  } else if (category !== "") {
    address = siteBaseUrl + "/cn/genres/" + pathEscape(category);
  }
  const document = fetchDocument(address + "?page=" + page);
  const items = parseCards(document);
  const hasMore = hasMorePages(document, page);
  if (items.length === 0 && (hasMore || (page === 1 && query === "" && category === ""))) {
    throw new Error("MissAV 未返回应有的目录页，请重试");
  }
  return { items, hasMore };
}

// 排行榜：四个榜的路径固定，分页走 ?page=N（实测 ?page=1/2 都返回 12 张卡片）。
const BOARDS = {
  "missav-today": "/cn/today-hot",
  "missav-weekly": "/cn/weekly-hot",
  "missav-monthly": "/cn/monthly-hot",
  "missav-uncensored": "/cn/uncensored-leak",
};

function rankingPage(boardId, page) {
  const id = String(boardId === undefined || boardId === null ? "" : boardId).trim();
  const path = BOARDS[id];
  if (!path) {
    throw new Error("未知榜单 " + id);
  }
  const index = Math.max(1, Math.min(Math.floor(Number(page) || 1), 1000000));
  const document = fetchDocument(siteBaseUrl + path + "?page=" + index);
  const items = parseCards(document);
  return {
    boardId: id,
    page: index,
    items: items.map((drama, cursor) => ({ rank: cursor + 1, drama: drama })),
    hasMore: items.length > 0 && hasMorePages(document, index),
  };
}

module.exports = {
  validCategory,
  rankingPage,
  author: authorPage,

  categories() {
    const document = fetchDocument(siteBaseUrl + "/cn/genres");
    const order = [];
    const names = {};
    for (const anchor of htmlNodes(document, tagged("a"))) {
      const slug = genreSlug(htmlAttr(anchor, "href"));
      if (slug === "" || !validCategory(slug)) {
        continue;
      }
      const name = htmlText(anchor);
      if (name === "") {
        continue;
      }
      // VR 是设备专属内容，手机上无片可播，直接不出现在分类里。
      if (slug === "VR" || name.trim().toUpperCase() === "VR") {
        continue;
      }
      if (!Object.prototype.hasOwnProperty.call(names, slug)) {
        names[slug] = name;
        order.push(slug);
      } else if (Array.from(name).length < Array.from(names[slug]).length) {
        names[slug] = name;
      }
    }
    // 无码厂牌不在 /cn/genres 里，单独补进来，放在最前（用户点名的入口优先可见）。
    const featured = UNCENSORED_SITES.map((entry) => ({ id: entry.id, name: truncate(entry.name, 48) }));
    const seen = new Set(featured.map((entry) => entry.id));
    const rest = order
      .filter((slug) => !seen.has(slug))
      .slice(0, 200)
      .map((slug) => ({ id: slug, name: truncate(names[slug], 48) }));
    return [...featured, ...rest];
  },

  catalogPage(page, category) {
    return fetchCatalogPage(page, category, "");
  },

  search(page, query) {
    query = query.trim();
    if (query === "" || query.length > 256) {
      throw new Error("MissAV 搜索关键词无效");
    }
    return fetchCatalogPage(page, "", query);
  },

  detail(sourceId) {
    if (!slugPattern.test(sourceId)) {
      throw new Error("MissAV 视频 ID 无效");
    }
    const pageUrl = siteBaseUrl + "/cn/" + sourceId;
    const document = fetchDocument(pageUrl);
    const metadata = metadataOf(document);
    const title = firstNonEmpty(heading(document), metadata["og:title"], metadata["twitter:title"]);
    if (title === "") {
      throw new Error("MissAV 详情缺少视频标题");
    }
    const description = firstNonEmpty(metadata["og:description"], metadata["description"]);
    const cover = coverAddress(firstNonEmpty(metadata["og:image"], metadata["twitter:image"], poster(document)));
    const drama = {
      id: host.dramaId(sourceId),
      source: host.source,
      sourceId,
      title: truncate(title, 512),
      name: truncate(title, 512),
      desc: truncate(description, 12000),
      intro: truncate(description, 12000),
      cover,
      coverUrl: cover,
      channelName: channel,
      categoryName: "视频",
      onlineDate: releaseDate(metadata["og:video:release_date"]),
      tags: tagsOf(document),
      totalEpisode: 1,
      episodeCount: 1,
    };
    // 女优 / 片商：站点详情页有 /cn/actresses/{名字} 和 /cn/makers/{名字} 链接
    const actresses = actressesOf(document);
    if (actresses.names.length > 0) {
      drama.actors = actresses.names;
      drama.author = actresses.names[0];
      // authorId 用女优名（该站女优页就是以名字作路径）
      drama.authorId = actresses.names[0];
      if (actresses.leadPath !== "") drama.authorUrl = actresses.leadPath;
    }
    const maker = makerOf(document);
    if (maker !== "") drama.maker = maker;
    const chapter = {
      id: host.chapterId(sourceId, sourceId),
      source: host.source,
      title: "正片",
      currentEpisode: 1,
      videoUrl: "missav-play://" + sourceId,
      pageUrl,
      referer: pageUrl,
    };
    return { drama, chapters: [chapter] };
  },

  resolveMedia(task) {
    const dramaPrefix = host.source + ":";
    const sourceId = task.dramaId.startsWith(dramaPrefix) ? task.dramaId.slice(dramaPrefix.length).trim() : "";
    if (!slugPattern.test(sourceId) || !task.chapter.id.startsWith(host.chapterId(sourceId, ""))) {
      throw new Error("MissAV 播放分集信息无效，请刷新详情");
    }
    const pageUrl = siteBaseUrl + "/cn/" + sourceId;
    const body = host.fetchText({ url: pageUrl, referer: siteBaseUrl + "/", userAgent }).body;
    const address = mediaAddress(body);
    if (address === "") {
      throw new Error("MissAV 页面里未解析到播放地址");
    }
    const levels = playlistLevels(address, pageUrl);
    if (levels.length === 0) {
      // 拉不到档位时退回旧路径：交给 App 自己拉 master，至少不会播不了。
      return host.prepareWebMedia({ url: address, referer: pageUrl }, channel);
    }
    const variants = levels.map((level) => ({
      url: level.url,
      referer: pageUrl,
      quality: level.quality,
    }));
    return {
      url: levels[0].url,
      referer: pageUrl,
      quality: levels[0].quality,
      variants: variants,
    };
  },
};
