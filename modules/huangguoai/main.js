const siteBaseUrl = "https://huangguoai.com";
const userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.6 Mobile/15E148 Safari/604.1";
const channel = "huangguoai.com";
// 2026-12-13 实测：网站搜索页 SSR 每页渲染 32 个结果卡片，API 支持 size=32 并返回全部；
// 此前写死 20 导致每页少 12 条（用户反馈「搜出来的太少，网站对不上」）。改为 32 与网站一致。
const searchPageSize = 32;
const edgeProtocol = "dx150-edge-v1";
const edgePlayback = "playback";
const edgeMaxSequence = 16384;
const edgeMaxLifetime = 600;
const edgeSessionFailure = "黄果播放会话已失效";
// 2026-11-25 逐个实测（4 个前缀 thu/pku/fdu/ttvoij × 4 个后缀）：
//   活的 → agdkczeyx.cc 全活 + lbvrhyir.cc 的 fdu/ttvoij
//   死的 → xxbgwypx.cc、ediayikma.cc 全部，以及 lbvrhyir.cc 的 thu/pku
// 上游只静态列了 8 个（还不一定有活的），这里把 16 个组合全列出来、活的排前面，
// 避免每次先等死域名超时。generatedMirrors 仍作为动态兜底。
const baseMirrors = [
  "https://thu.agdkczeyx.cc",
  "https://ea3.aqkmowihz.cc",
  "https://pku.agdkczeyx.cc",
  "https://fdu.agdkczeyx.cc",
  "https://ttvoij.agdkczeyx.cc",
  "https://fdu.lbvrhyir.cc",
  "https://ttvoij.lbvrhyir.cc",
  "https://huangguoai.com",
  "https://thu.lbvrhyir.cc",
  "https://pku.lbvrhyir.cc",
  "https://thu.xxbgwypx.cc",
  "https://pku.xxbgwypx.cc",
  "https://fdu.xxbgwypx.cc",
  "https://ttvoij.xxbgwypx.cc",
  "https://thu.ediayikma.cc",
  "https://pku.ediayikma.cc",
  "https://fdu.ediayikma.cc",
  "https://ttvoij.ediayikma.cc",
];
// 实测发现还有第 5 个后缀 aqkmowihz.cc（上面 baseMirrors 里没列），
// 它的 ea3 前缀节点 API 完全可用，一并纳入动态生成。
const mirrorDomains = ["agdkczeyx.cc", "lbvrhyir.cc", "aqkmowihz.cc", "xxbgwypx.cc", "ediayikma.cc"];
// 官方 4 个分类（/api/site/categories/video 实测）+ 官网首页 20 个热门标签。
// 标签走 /api/videos/tag/{中文名}，实测必须用中文名（英文 slug 返回空）。
// tag 项的 apiName 存中文，用于 URL 编码；name 是界面显示名。
const categories = [
  // 官网导航第 2 个频道「黄果原创」（/original/）。该频道没有公开 JSON 接口
  // （/api/videos/category/original 返回「分类不存在」），走官网 SSR 页面解析。
  { id: "original", name: "黄果原创" },
  // 2026-12-02 实测：ai-huanlian / ai-mogai 在主域名和全部镜像均返回
  // HTTP 410「内容已下线」，站点已撤掉这两个分类；留着只会让用户点进去
  // 看到「暂时无法加载」。等站点恢复再补回来，不硬造空分类。
  { id: "ai-duanju", name: "AI 短剧" },
  { id: "ai-manju", name: "AI 漫剧" },
  // 官网首页「热门标签」20 个（顺序同首页）+ 年下；slug 为官网 /tag/<slug>/ 路径。
  // 2026-12-19 实测：标签接口 /api/videos/tag/{中文名} 默认排序是站内热榜，
  // 和官网标签页的「综合(热门优先)」顺序对不上（网页 dushi 首条 2833，接口首条 12），
  // 所以标签分类也改走官网标签页 SSR 解析，样式与首页/原创保持一致。
  { id: "tag-dushi", name: "都市", apiName: "都市", slug: "dushi" },
  { id: "tag-xiandai", name: "现代", apiName: "现代", slug: "xiandai" },
  { id: "tag-shunv", name: "熟女", apiName: "熟女", slug: "shunv" },
  { id: "tag-luanlun", name: "乱伦", apiName: "乱伦", slug: "luanlun" },
  { id: "tag-dananzhu", name: "大男主", apiName: "大男主", slug: "dananzhu" },
  { id: "tag-lvmao", name: "绿帽", apiName: "绿帽", slug: "lvmao" },
  { id: "tag-hougong", name: "后宫", apiName: "后宫", slug: "hougong" },
  { id: "tag-muzi", name: "母子", apiName: "母子", slug: "muzi" },
  { id: "tag-xiaoyuan", name: "校园", apiName: "校园", slug: "xiaoyuan" },
  { id: "tag-xitong", name: "系统", apiName: "系统", slug: "xitong" },
  { id: "tag-qihuan", name: "奇幻", apiName: "奇幻", slug: "qihuan" },
  { id: "tag-gufeng", name: "古风", apiName: "古风", slug: "gufeng" },
  { id: "tag-naodong", name: "脑洞", apiName: "脑洞", slug: "naodong" },
  { id: "tag-ntr", name: "NTR", apiName: "ntr", slug: "ntr" },
  { id: "tag-tianchong", name: "甜宠", apiName: "甜宠", slug: "tianchong" },
  { id: "tag-zhichang", name: "职场", apiName: "职场", slug: "zhichang" },
  { id: "tag-danvzhu", name: "大女主", apiName: "大女主", slug: "danvzhu" },
  { id: "tag-nixi", name: "逆袭", apiName: "逆袭", slug: "nixi" },
  { id: "tag-tongxue", name: "同学", apiName: "同学", slug: "tongxue" },
  { id: "tag-chuanyue", name: "穿越", apiName: "穿越", slug: "chuanyue" },
  { id: "tag-nianxia", name: "年下", apiName: "年下", slug: "nianxia" },
];
const rankingBoards = {
  "huangguo-hot": { name: "热播榜", path: "hot" },
  "huangguo-recommend": { name: "推荐榜", path: "recommend" },
  "huangguo-potential": { name: "潜力榜", path: "potential" },
};

const sourceIdPattern = /^[a-zA-Z0-9_-]{1,100}$/;
const titleFragmentPattern = /(?:\b(?:class|type|title|aria-label)\s*=|(?:data|ata)-search-input|hg-search(?:__|-))/i;
const episodeNumberPattern = /(?:第\s*0*(\d+)\s*(?:集|话|期)|(?:更新至|共|全)\s*0*(\d+)\s*(?:集|话|期)|(?:episode|ep)\s*#?\s*0*(\d+))/i;

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function byteLength(text) {
  return host.utf8Encode(text).length;
}

function firstNonEmpty(...values) {
  for (const value of values) {
    if (typeof value === "string" && value.trim() !== "") {
      return value.trim();
    }
  }
  return "";
}

function mapString(row, ...keys) {
  if (!isRecord(row)) {
    return "";
  }
  for (const key of keys) {
    const value = row[key];
    if (typeof value === "string") {
      const trimmed = value.trim();
      if (trimmed !== "") {
        return trimmed;
      }
    } else if (typeof value === "boolean" || typeof value === "number") {
      return String(value);
    }
  }
  return "";
}

function mapStringSlice(row, ...keys) {
  const found = [];
  const add = (text) => {
    text = String(text).trim();
    if (text !== "" && !found.includes(text)) {
      found.push(text);
    }
  };
  if (!isRecord(row)) {
    return found;
  }
  for (const key of keys) {
    const value = row[key];
    if (typeof value === "string") {
      for (const part of value.split(/[,\/，、]/)) {
        add(part);
      }
    } else if (Array.isArray(value)) {
      for (const item of value) {
        if (isRecord(item)) {
          const name = mapString(item, "name", "title", "label", "tag");
          if (name !== "") {
            add(name);
          }
          continue;
        }
        add(item === null ? "<nil>" : typeof item === "object" ? JSON.stringify(item) : item);
      }
    }
  }
  return found;
}

function atoi(text) {
  return /^[+-]?\d+$/.test(text) ? parseInt(text, 10) : NaN;
}

function goJson(value) {
  return JSON.stringify(value).replace(/[<>&\u2028\u2029]/g, (character) => "\\u" + character.charCodeAt(0).toString(16).padStart(4, "0"));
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

/// 秒数 → 时长文本（193 → 3:13，3725 → 1:02:05）
function clockText(seconds) {
  const total = Math.trunc(Number(seconds));
  if (!Number.isFinite(total) || total <= 0) return "";
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const sec = total % 60;
  return h > 0 ? h + ":" + pad2(m) + ":" + pad2(sec) : m + ":" + pad2(sec);
}

function normalizeViews(text) {
  text = text.trim();
  if (text === "") {
    return "";
  }
  if (text.includes("次播放")) {
    return text;
  }
  if (/[w万]/.test(text.toLowerCase())) {
    return text + "次播放";
  }
  if (!/^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(text)) {
    return text;
  }
  const number = Number(text);
  return number <= 0 ? "" : String(number) + "次播放";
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
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/.test(value)) {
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

/// 封面图归一化（2026-12-13 实测，与 91porna 同款图片服务）：
/// 站点 API 返回的封面是 pic.hfdqcn.cn 上的加密图（content-type: binary/octet-stream，
/// 字节是强加密，浏览器 <img> 和 App 都显示不了），真实浏览器靠前端 JS 把图片基址
/// 换成 new2.hfdqcn.cn、并在原路径后追加 .webp 才拿到明文图。
/// 抓包实证：浏览器首页 24 条图片请求里 17 条是 new2.hfdqcn.cn/<原路径>.webp，仅 1 条 pic。
/// App 若直接拿到加密地址会解码失败 → 触发超时 + 串行 repair 重试 → 封面加载特别慢。
/// 这里在模块侧就转换成浏览器同款明文地址，App 拿到即可秒显；同时剥掉 2 小时时效的
/// auth_key 签名，避免 App 缓存剧集数据过期后图片失效。
function stableCover(raw) {
  const address = parseAddress(raw);
  if (!address || !address.hostname) return raw;
  const host = address.hostname.toLowerCase();
  const path = address.path || "";
  // 只有 hfdqcn 图片域名需要转换；已是 new2 的直接用。
  if (host.indexOf("hfdqcn.cn") >= 0 && host !== "new2.hfdqcn.cn") {
    // 转换服务要求「保留原扩展名再追加 .webp」：pic/x.jpg → new2/x.jpg.webp。
    // 直接替换成 x.webp 会 404（实测）。
    if (/\.(webp|jpeg|jpg|png|gif)$/i.test(path)) {
      return address.scheme + "://new2.hfdqcn.cn" + path + ".webp";
    }
  }
  // 其它域名：剥掉 auth_key 查询串让缓存长期有效。
  if (address.query === "") return raw;
  return address.scheme + "://" + address.host + address.path;
}

function goUnquote(text) {
  if (text.includes("\n")) {
    return null;
  }
  const simple = { a: 7, b: 8, f: 12, n: 10, r: 13, t: 9, v: 11, "\\": 92, '"': 34 };
  const bytes = [];
  const pushText = (value) => {
    for (const byte of host.utf8Encode(value)) {
      bytes.push(byte);
    }
  };
  for (let index = 0; index < text.length; index++) {
    const character = text[index];
    if (character === '"') {
      return null;
    }
    if (character !== "\\") {
      pushText(character);
      continue;
    }
    const escape = text[++index];
    if (escape === undefined) {
      return null;
    }
    if (Object.prototype.hasOwnProperty.call(simple, escape)) {
      bytes.push(simple[escape]);
    } else if (escape === "x") {
      const hex = text.slice(index + 1, index + 3);
      if (!/^[0-9a-fA-F]{2}$/.test(hex)) {
        return null;
      }
      bytes.push(parseInt(hex, 16));
      index += 2;
    } else if (escape === "u" || escape === "U") {
      const size = escape === "u" ? 4 : 8;
      const hex = text.slice(index + 1, index + 1 + size);
      const code = /^[0-9a-fA-F]+$/.test(hex) && hex.length === size ? parseInt(hex, 16) : -1;
      if (code < 0 || code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff)) {
        return null;
      }
      pushText(String.fromCodePoint(code));
      index += size;
    } else if (escape >= "0" && escape <= "7") {
      const octal = text.slice(index, index + 3);
      if (!/^[0-7]{3}$/.test(octal) || parseInt(octal, 8) > 255) {
        return null;
      }
      bytes.push(parseInt(octal, 8));
      index += 2;
    } else {
      return null;
    }
  }
  return host.utf8Decode(bytes);
}

function normalizeMediaUrl(pageUrl, raw) {
  raw = htmlUnescape(String(raw || "")).trim().replace(/^[ \t\r\n"']+|[ \t\r\n"']+$/g, "");
  if (raw === "") {
    return "";
  }
  const unquoted = goUnquote(raw.replace(/"/g, '\\"'));
  if (unquoted !== null) {
    raw = unquoted;
  }
  raw = raw.replace(/\\\//g, "/");
  const resolved = resolveUrl(pageUrl, raw);
  const lower = resolved.toLowerCase();
  return lower.includes(".m3u8") || lower.includes(".mp4") ? resolved : "";
}

function queryEscape(text) {
  return encodeURIComponent(text)
    .replace(/[!'()*]/g, (character) => "%" + character.charCodeAt(0).toString(16).toUpperCase())
    .replace(/%20/g, "+");
}

function encodeQuery(params) {
  return Object.keys(params)
    .sort()
    .map((key) => queryEscape(key) + "=" + queryEscape(String(params[key])))
    .join("&");
}

function base64UrlEncode(data) {
  return host.base64Encode(data).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(text) {
  if (typeof text !== "string" || !/^[A-Za-z0-9_-]*$/.test(text) || text.length % 4 === 1) {
    return null;
  }
  try {
    return host.base64Decode(text.replace(/-/g, "+").replace(/_/g, "/"));
  } catch (error) {
    return null;
  }
}

function episodeIndex(text, fallback) {
  const match = text.match(episodeNumberPattern);
  if (match) {
    for (const group of match.slice(1)) {
      if (group !== undefined && group !== "") {
        const number = parseInt(group, 10);
        if (number > 0) {
          return number;
        }
      }
    }
  }
  return fallback;
}

function chapterEpisode(chapter, fallback) {
  const current = chapter.currentEpisode;
  if (Number.isInteger(current) && current > 0) {
    return current;
  }
  if (typeof current === "string") {
    return episodeIndex(current, fallback);
  }
  return episodeIndex(chapter.title || "", fallback);
}

function cleanId(text) {
  text = htmlUnescape(text).trim().replace(/^[ /\t\r\n"']+|[ /\t\r\n"']+$/g, "");
  const cut = text.search(/[?#]/);
  return cut < 0 ? text : text.slice(0, cut);
}

function detailIdFrom(text) {
  const parsed = parseAddress(htmlUnescape(text));
  const parts = (parsed ? parsed.path : text).replace(/^\/+|\/+$/g, "").split("/");
  for (let index = 0; index + 1 < parts.length; index++) {
    if (parts[index] === "detail") {
      return cleanId(parts[index + 1]);
    }
  }
  return "";
}

function titleNeedsRepair(title, sourceId) {
  title = title.trim();
  return title === "" || title === sourceId || title === "短剧" || title === "搜索" || titleFragmentPattern.test(title) || (title.includes("搜索记录") && title.includes("暂无搜索记录"));
}

function mapEpisodes(row) {
  for (const key of ["episode_count", "episodeCount", "total_episodes", "totalEpisodes", "totalEpisode", "total_episode", "episodes", "total"]) {
    const count = atoi(mapString(row, key));
    if (count > 0) {
      return String(count);
    }
  }
  return "";
}

function dramaFromMap(row, pageUrl, category) {
  let sourceId = firstNonEmpty(mapString(row, "id"), mapString(row, "videoId"), mapString(row, "video_id"), mapString(row, "vid"), mapString(row, "slug"));
  if (sourceId === "") {
    for (const value of Object.values(row)) {
      if (typeof value === "string") {
        const id = detailIdFrom(value);
        if (id !== "") {
          sourceId = id;
          break;
        }
      }
    }
  }
  const detailId = detailIdFrom(sourceId);
  if (detailId !== "") {
    sourceId = detailId;
  }
  sourceId = cleanId(sourceId);
  if (sourceId === "") {
    return null;
  }
  const title = firstNonEmpty(mapString(row, "title"), mapString(row, "name"), mapString(row, "videoTitle"), mapString(row, "video_title"), mapString(row, "videoName"), mapString(row, "video_name"));
  if (titleNeedsRepair(title, sourceId)) {
    return null;
  }
  const cover = stableCover(resolveUrl(pageUrl, firstNonEmpty(...["cover", "coverUrl", "cover_url", "coverImage", "cover_image", "image", "imageUrl", "thumbnail", "poster", "posterUrl"].map((key) => mapString(row, key)))));
  const description = firstNonEmpty(mapString(row, "desc"), mapString(row, "description"), mapString(row, "intro"), mapString(row, "summary"));
  const episodes = mapEpisodes(row);
  let status = "";
  const finished = mapString(row, "is_finished").toLowerCase();
  if (finished === "true" || finished === "1") {
    status = "finished";
  } else if (finished === "false" || finished === "0") {
    status = "ongoing";
  }
  let remark = firstNonEmpty(mapString(row, "vod_remarks"), mapString(row, "remark"), mapString(row, "remarks"));
  if (remark === "" && episodes !== "") {
    remark = status === "finished" ? "全" + episodes + "集" : "更新至 " + episodes + " 集";
  }
  const viewKeys = ["views", "view_count", "viewCount", "view_num", "viewNum", "views_text", "view_count_text", "play_count", "playCount", "play_num", "playNum", "play_count_text", "hits", "hit_count", "plays", "play"];
  // 站点接口用 created_at / new_at 装上架时间（实测 2026-12-01 21:40:49），
  // 之前没列进 dateKeys 导致 onlineDate 一直是空的。
  const dateKeys = ["onlineDate", "online_date", "online_time", "onlineTime", "publish_date", "publishDate", "publish_time", "publishTime", "release_date", "releaseDate", "created_at", "new_at"];
  const drama = {
    id: host.dramaId(sourceId),
    source: host.source,
    sourceId,
    title,
    name: title,
    desc: description,
    intro: description,
    cover,
    coverUrl: cover,
    totalEpisode: episodes,
    episodeCount: episodes,
    categoryName: category,
    channelName: channel,
    remark,
    score: firstNonEmpty(mapString(row, "score"), mapString(row, "rating")),
    views: normalizeViews(firstNonEmpty(...viewKeys.map((key) => mapString(row, key)))),
    onlineDate: releaseDate(firstNonEmpty(...dateKeys.map((key) => mapString(row, key)))),
    releaseStatus: status,
  };
  // 接口里 duration 是秒数（193），之前完全没用上
  const durationSeconds = firstNonEmpty(
    mapString(row, "duration"),
    mapString(row, "duration_sec"),
    mapString(row, "video_duration"),
    mapString(row, "length"),
  );
  const durationText = clockText(durationSeconds);
  if (durationText !== "") {
    drama.durationText = durationText;
  }
  const tags = mapStringSlice(row, "tags", "tag", "categories", "category");
  if (tags.length > 0) {
    drama.tags = tags;
  }
  return drama;
}

function parseCards(value, pageUrl, category) {
  const seen = new Set();
  const items = [];
  const walk = (node) => {
    if (Array.isArray(node)) {
      for (const item of node) {
        walk(item);
      }
    } else if (isRecord(node)) {
      const drama = dramaFromMap(node, pageUrl, category);
      if (drama !== null) {
        if (!seen.has(drama.sourceId)) {
          seen.add(drama.sourceId);
          items.push(drama);
        }
        return;
      }
      for (const child of Object.values(node)) {
        walk(child);
      }
    }
  };
  walk(value);
  return items;
}

/// 抓官网 SSR 页面 HTML。官网首页的「黄果原创」板块与 /original/ 频道没有对应
/// 的公开 JSON 接口（/api/videos/category/original 返回「分类不存在」，
/// /api/home 也不含原创板块），但服务端渲染的 HTML 里直接带了卡片列表。
function fetchPageHtml(path) {
  const address = siteBaseUrl + path;
  const response = host.fetchText({ url: address, referer: siteBaseUrl + "/", mirrors: urlCandidates(address) });
  return response.body || "";
}

function firstMatch(text, pattern) {
  const matched = pattern.exec(text);
  return matched ? matched[1] : "";
}

/// 把 SSR 卡片 HTML 解析成与接口同形的数据行，再交给 dramaFromMap，
/// 确保封面 new2 明文地址、字段规则和 API 路径完全一致。
function cardsFromHtml(html, defaultCategory) {
  const items = [];
  const seen = new Set();
  let source = String(html || "");
  const footerAt = source.indexOf('<div class="hg-footer');
  if (footerAt > 0) {
    source = source.slice(0, footerAt);
  }
  const chunks = source.split('<div class="hg-drama-card"');
  for (let index = 1; index < chunks.length; index++) {
    const chunk = chunks[index];
    // 只认带 data-track-item-id 的正式卡片：页头隐藏的「搜索建议·猜你喜欢」
    // 也是 hg-drama-card 结构但没有追踪属性，不能混进列表（会在首页/标签页
    // 顶部多出几张不属于当前列表的卡片）。
    const tagEnd = chunk.indexOf(">");
    if (tagEnd < 0 || chunk.slice(0, tagEnd).indexOf('data-track-item-id="') < 0) {
      continue;
    }
    const idMatch = /\/video\/(\d+)\//.exec(chunk);
    if (!idMatch) continue;
    const sourceId = idMatch[1];
    if (seen.has(sourceId)) continue;
    let title = htmlUnescape(firstMatch(chunk, /class="hg-drama-card__title"[^>]*>\s*<a[^>]*>([^<]+)<\/a>/)).trim();
    if (title === "") {
      title = htmlUnescape(firstMatch(chunk, /data-track-title="([^"]*)"/)).trim();
    }
    if (title === "") continue;
    const cover = htmlUnescape(firstMatch(chunk, /data-src="([^"]+)"/)).trim();
    const score = firstMatch(chunk, /class="hg-drama-card__score"[^>]*>([^<]+)</).replace(/分$/, "").trim();
    const episodeText = firstMatch(chunk, /class="hg-drama-card__episode"[^>]*>([^<]+)</).trim();
    let original = false;
    const badgeRe = /class="hg-drama-card__badge[^"]*"[^>]*>([^<]+)</g;
    let badge;
    while ((badge = badgeRe.exec(chunk)) !== null) {
      if (htmlUnescape(badge[1]).trim() === "原创") original = true;
    }
    const tags = [];
    const tagRe = /class="hg-tag"[^>]*>([^<]+)</g;
    let tag;
    while ((tag = tagRe.exec(chunk)) !== null) {
      const text = htmlUnescape(tag[1]).trim();
      if (text !== "" && !tags.includes(text)) tags.push(text);
    }
    let episodeCount = "";
    let finished = "";
    const totalMatch = /(?:共|全)\s*(\d+)\s*集/.exec(episodeText);
    const updateMatch = /更新(?:至|到)?\s*(\d+)\s*集/.exec(episodeText);
    if (totalMatch) {
      episodeCount = totalMatch[1];
      finished = "true";
    } else if (updateMatch) {
      episodeCount = updateMatch[1];
      finished = "false";
    }
    const typeName = firstMatch(chunk, /data-track-type-name="([^"]*)"/);
    let categoryName = defaultCategory || "";
    if (original) {
      categoryName = "黄果原创";
    } else if (typeName.indexOf("漫剧") >= 0) {
      categoryName = "AI 漫剧";
    } else if (typeName.indexOf("短剧") >= 0) {
      categoryName = "AI 短剧";
    }
    const row = { id: sourceId, title, cover, score, tags, remark: episodeText };
    if (episodeCount !== "") row.episode_count = episodeCount;
    if (finished !== "") row.is_finished = finished;
    const drama = dramaFromMap(row, siteBaseUrl + "/video/" + sourceId + "/", categoryName);
    if (drama === null) continue;
    seen.add(sourceId);
    items.push(drama);
  }
  return items;
}

function rehost(raw, mirror) {
  const address = parseAddress(raw);
  const target = parseAddress(mirror);
  if (!address || !target || target.host === "") {
    return "";
  }
  return target.scheme + "://" + target.host + raw.slice((address.scheme + "://" + address.host).length);
}

function generatedMirrors(seed, count) {
  const found = [];
  const seen = new Set();
  for (let index = 0; found.length < count && index < count * 4; index++) {
    const hex = host.hexEncode(host.sha256(host.utf8Encode(seed + ":" + index)));
    let sub = hex.slice(0, 6).replace(/^[0-9]+/, "");
    if (sub.length < 4) {
      sub = hex.slice(6, 12);
    }
    if (sub.length > 6) {
      sub = sub.slice(0, 6);
    }
    if (sub.length < 3 || seen.has(sub)) {
      continue;
    }
    seen.add(sub);
    found.push("https://" + sub + "." + mirrorDomains[found.length % mirrorDomains.length]);
  }
  return found;
}

function urlCandidates(raw) {
  const address = parseAddress(raw);
  if (!address || address.hostname !== "huangguoai.com") {
    return [raw];
  }
  const found = [];
  const add = (candidate) => {
    if (candidate !== "" && !found.includes(candidate)) {
      found.push(candidate);
    }
  };
  // 主域名优先：实测 huangguoai.com 直连 200，放第一位让绝大多数请求一次命中，
  // 不再先试一堆生成镜像/死域名等超时（这是「进去刷新很久」的主因）。
  add(raw);
  // 生成镜像从 8 个减到 3 个，只作兜底——站点稳定的时候根本用不到。
  for (const generated of generatedMirrors(raw, 3)) {
    add(rehost(raw, generated));
  }
  baseMirrors.forEach((mirror) => add(rehost(raw, mirror)));
  return found.length === 0 ? [raw] : found;
}

function apiReply(text) {
  let reply;
  try {
    reply = JSON.parse(text);
  } catch (error) {
    throw new Error("黄果接口返回格式无效：" + error.message);
  }
  if (reply === null) {
    reply = {};
  }
  if (!isRecord(reply) || !(reply.status === undefined || reply.status === null || Number.isInteger(reply.status)) || !(reply.msg === undefined || reply.msg === null || typeof reply.msg === "string")) {
    throw new Error("黄果接口返回格式无效：字段类型不符");
  }
  if (reply.status !== 1) {
    throw new Error("黄果接口返回失败：" + firstNonEmpty(reply.msg || "", "未知错误"));
  }
  return reply.data === undefined ? null : reply.data;
}

function api(path) {
  // 站点已停用 /api/edge/request（POST 转发一律返回 503「接口已停用」），
  // 但目标路径本身是可以直接访问的（实测 /api/videos/xxx 返回 200），
  // 所以这里直连，不再包一层转发。
  const address = siteBaseUrl + path;
  const response = host.fetchText({ url: address, referer: siteBaseUrl + "/", mirrors: urlCandidates(address) });
  return apiReply(response.body);
}

function dataShapeError(message) {
  return new Error("黄果接口数据格式已变化：" + message);
}

function chapterOf(sourceId, episode, title) {
  let key = "auto-1";
  let pageUrl = siteBaseUrl + "/video/" + sourceId + "/";
  if (episode > 1) {
    key = "ep-" + episode;
    pageUrl += key + "/";
  }
  return { id: host.chapterId(sourceId, key), source: host.source, title: firstNonEmpty(title, "第" + episode + "集"), pageUrl, currentEpisode: episode };
}

function sortChapters(chapters) {
  return chapters
    .map((chapter, position) => ({ chapter, position }))
    .sort((left, right) => left.chapter.currentEpisode - right.chapter.currentEpisode || (left.chapter.id < right.chapter.id ? -1 : left.chapter.id > right.chapter.id ? 1 : left.position - right.position))
    .map((entry) => entry.chapter);
}

function uniqueChapters(chapters) {
  const seen = new Set();
  return chapters.filter((chapter, index) => {
    const key = chapter.id || chapter.videoUrl || "idx_" + index;
    if (seen.has(key)) {
      return false;
    }
    seen.add(key);
    return true;
  });
}

function edgePost(base, body) {
  return host.fetch({
    method: "POST",
    url: base + "/api/" + edgePlayback + "/request",
    body: goJson(body),
    headers: { "Content-Type": "application/json", "User-Agent": userAgent, Origin: base, Referer: base + "/", "Accept-Language": "zh-CN,zh;q=0.9" },
    limit: 2 << 20,
    timeoutMs: 12000,
    anyStatus: true,
  });
}

function nowSeconds() {
  return Math.floor(Date.now() / 1000);
}

function stringFields(value, keys) {
  return keys.every((key) => value[key] === undefined || value[key] === null || typeof value[key] === "string");
}

function integerFields(value, keys) {
  return keys.every((key) => value[key] === undefined || value[key] === null || Number.isInteger(value[key]));
}

function openEdgeSession(base) {
  const failure = new Error("黄果播放会话握手失败，请稍后重试");
  const pair = host.ecdhP256KeyPair();
  const response = edgePost(base, { client_pub: base64UrlEncode(pair.publicKey), type: "hello", v: 1 });
  let hello;
  try {
    hello = JSON.parse(response.body);
  } catch (error) {
    throw failure;
  }
  if (hello === null) {
    hello = {};
  }
  if (
    response.status !== 200 ||
    !isRecord(hello) ||
    !stringFields(hello, ["type", "kid", "sid", "site", "server_pub", "salt"]) ||
    !integerFields(hello, ["server_time", "expires_at"]) ||
    hello.type !== "hello" ||
    !hello.kid ||
    !hello.sid ||
    !hello.site ||
    (hello.expires_at || 0) <= (hello.server_time || 0)
  ) {
    throw failure;
  }
  const serverPublic = base64UrlDecode(hello.server_pub || "");
  const salt = base64UrlDecode(hello.salt || "");
  if (serverPublic === null || salt === null || salt.length !== 32) {
    throw failure;
  }
  let secret;
  try {
    secret = host.ecdhP256(pair.privateKey, serverPublic);
  } catch (error) {
    throw failure;
  }
  const info = [edgeProtocol, edgePlayback, hello.site, hello.kid, hello.sid].join("\n");
  const lifetime = Math.min(hello.expires_at - (hello.server_time || 0), edgeMaxLifetime);
  return {
    base,
    info,
    kid: hello.kid,
    sid: hello.sid,
    offset: (hello.server_time || 0) - nowSeconds(),
    expires: Date.now() + lifetime * 1000,
    sequence: 0,
    requestKey: host.hexEncode(host.hkdfSha256(secret, salt, info + "\nreq", 32)),
    responseKey: host.hexEncode(host.hkdfSha256(secret, salt, info + "\nres", 32)),
  };
}

function sessionUsable(session, base) {
  return session !== null && session.base === base && session.sequence < edgeMaxSequence && Date.now() + 5000 < session.expires;
}

function edgeExchange(session, method, path, body, contentType) {
  session.sequence++;
  host.cacheSet("edge-session", JSON.stringify(session), 0);
  const sequence = session.sequence;
  const stamp = nowSeconds() + session.offset;
  const nonce = new Uint8Array(12);
  nonce[8] = (sequence >>> 24) & 255;
  nonce[9] = (sequence >>> 16) & 255;
  nonce[10] = (sequence >>> 8) & 255;
  nonce[11] = sequence & 255;
  const associated = (direction) => [session.info, direction, String(sequence), String(stamp)].join("\n");
  const packet = goJson({ request: { body: host.base64Encode(body), content_type: contentType, method, path } });
  const sealed = host.aesGcmSeal(host.hexDecode(session.requestKey), nonce, packet, associated("req"));
  const response = edgePost(session.base, { ciphertext: base64UrlEncode(sealed), kid: session.kid, seq: sequence, sid: session.sid, ts: stamp, type: "call", v: 1 });
  const expired = new Error(edgeSessionFailure);
  expired.session = true;
  let result;
  try {
    result = JSON.parse(response.body);
  } catch (error) {
    throw expired;
  }
  if (result === null) {
    result = {};
  }
  if (
    response.status !== 200 ||
    !isRecord(result) ||
    !stringFields(result, ["type", "sid", "ciphertext"]) ||
    !(result.seq === undefined || result.seq === null || (Number.isInteger(result.seq) && result.seq >= 0 && result.seq <= 4294967295)) ||
    result.type !== "result" ||
    result.sid !== session.sid ||
    result.seq !== sequence
  ) {
    throw expired;
  }
  const encrypted = base64UrlDecode(result.ciphertext || "");
  if (encrypted === null) {
    throw expired;
  }
  let plain;
  try {
    plain = host.aesGcmOpen(host.hexDecode(session.responseKey), nonce, encrypted, associated("res"));
  } catch (error) {
    throw expired;
  }
  let inner;
  try {
    inner = JSON.parse(host.utf8Decode(plain));
  } catch (error) {
    throw new Error("黄果接口返回格式无效：" + error.message);
  }
  if (inner === null) {
    inner = {};
  }
  if (!isRecord(inner) || !integerFields(inner, ["status"]) || !stringFields(inner, ["body"])) {
    throw new Error("黄果接口返回格式无效：字段类型不符");
  }
  const status = inner.status || 0;
  if (status < 200 || status >= 300) {
    throw new Error("黄果接口返回失败：HTTP " + status);
  }
  return host.utf8Decode(host.base64Decode(inner.body || ""));
}

function edgeCall(method, path, body, contentType) {
  const base = firstNonEmpty(host.preferredSite(), siteBaseUrl).replace(/\/+$/, "");
  const data = host.exclusive(() => {
    for (let attempt = 0; ; attempt++) {
      const cached = host.cacheGet("edge-session");
      let session = cached === null ? null : JSON.parse(cached);
      if (!sessionUsable(session, base)) {
        session = openEdgeSession(base);
        host.cacheSet("edge-session", JSON.stringify(session), 0);
      }
      try {
        return edgeExchange(session, method, path, body, contentType);
      } catch (error) {
        host.cacheSet("edge-session", null, 0);
        if (!error.session || attempt > 0) {
          throw error;
        }
      }
    }
  });
  return apiReply(data);
}

function playUrl(sourceId, episode) {
  if (!sourceIdPattern.test(sourceId) || episode < 1) {
    throw new Error("黄果集数无效");
  }
  const play = edgeCall("POST", "/api/videos/" + encodeURIComponent(sourceId) + "/episodes/" + episode + "/playback", "{}", "application/json");
  const streams = isRecord(play) ? play.streams : null;
  if (streams !== undefined && streams !== null && (!isRecord(streams) || !stringFields(streams, ["main", "hevc"]))) {
    throw dataShapeError("播放地址字段类型不符");
  }
  const found = isRecord(streams) ? firstNonEmpty(streams.main || "", streams.hevc || "") : "";
  return normalizeMediaUrl(siteBaseUrl + "/", found);
}

function rankingMetric(row) {
  const label = mapString(row, "metric_label");
  const text = mapString(row, "metric_value");
  const value = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(text) ? Number(text) : NaN;
  if (label === "" || isNaN(value)) {
    return "";
  }
  if (value >= 10000) {
    return label + " " + (value / 10000).toFixed(1) + "万";
  }
  return label + " " + String(value);
}

function parseRanking(rows, pageUrl) {
  const failure = new Error("黄果未返回有效榜单");
  if (!Array.isArray(rows) || rows.length === 0 || rows.length > 100) {
    throw failure;
  }
  const items = [];
  const seen = new Set();
  rows.forEach((row, index) => {
    if (!isRecord(row)) {
      throw failure;
    }
    row.id = row.video_id === undefined ? null : row.video_id;
    const drama = dramaFromMap(row, pageUrl, mapString(row, "cate_name"));
    if (drama === null || !sourceIdPattern.test(drama.sourceId) || seen.has(drama.sourceId)) {
      throw failure;
    }
    seen.add(drama.sourceId);
    let rank = atoi(mapString(row, "rank"));
    if (!(rank >= 1)) {
      rank = index + 1;
    }
    const item = { rank, drama };
    const metric = rankingMetric(row);
    if (metric !== "") {
      item.metric = metric;
    }
    items.push(item);
  });
  return { items, totalPages: 1 };
}

/// 旧版「全部」的聚合逻辑，保留做首页 HTML 解析失败时的兜底。
function aggregateCategories(page) {
  let items = [];
  const failures = [];
  let more = false;
  for (const entry of categories) {
    if (entry.id === "original") {
      continue;
    }
    let found = [];
    try {
      // 热门标签走 /api/videos/tag/{中文名}；官方分类走 /api/videos/category/{route}。
      // 标签接口不能加 sort=new：new 排序下各标签头几部都是同一批全站最新片。
      const path = entry.apiName
        ? "/api/videos/tag/" + encodeURIComponent(entry.apiName)
        : "/api/videos/category/" + encodeURIComponent(entry.id);
      const body = api(path + "?page=" + page + "&size=24");
      found = parseCards(body, siteBaseUrl + "/", entry.name);
    } catch (error) {
      failures.push(entry.name + ": " + error.message);
    }
    items = items.concat(found);
    more = more || found.length >= 24;
  }
  return { items, hasMore: more || failures.length > 0, warning: failures.join("\n") };
}

/// 官网标签页（/tag/<slug>/，分页 /tag/<slug>/page/N/）：SSR 卡片列表，
/// 顺序对齐官网页面（综合排序），不再用排序对不上的标签 JSON 接口。
function tagCatalog(page, entry) {
  const path = page <= 1
    ? "/tag/" + entry.slug + "/"
    : "/tag/" + entry.slug + "/page/" + page + "/";
  try {
    const html = fetchPageHtml(path);
    const items = cardsFromHtml(html, entry.name);
    if (items.length > 0) {
      let hasMore = items.length >= 20;
      const pages = parseInt(firstMatch(html, /data-pages="(\d+)"/), 10);
      if (Number.isFinite(pages) && pages > 0) {
        hasMore = page < pages;
      }
      return { items, hasMore };
    }
  } catch (error) {
    // 标签页改版/解析不到卡片时退回标签 JSON 接口，别让分类空白。
  }
  const body = api("/api/videos/tag/" + encodeURIComponent(entry.apiName) + "?page=" + page + "&size=24");
  const items = parseCards(body, siteBaseUrl + "/", entry.name);
  return { items, hasMore: items.length >= 24 };
}

/// 官网「黄果原创」频道（/original/，分页 /original/2/ …）：页面为 SSR 卡片列表。
function originalCatalog(page) {
  const path = page <= 1 ? "/original/" : "/original/" + page + "/";
  const html = fetchPageHtml(path);
  const items = cardsFromHtml(html, "黄果原创");
  if (items.length === 0) {
    throw new Error("黄果原创列表解析为空");
  }
  let hasMore = items.length >= 20;
  const pages = parseInt(firstMatch(html, /data-pages="(\d+)"/), 10);
  if (Number.isFinite(pages) && pages > 0) {
    hasMore = page < pages;
  }
  return { items, hasMore };
}

module.exports = {
  validCategory(category) {
    return categories.some((entry) => entry.id === category);
  },

  categories() {
    return categories.slice();
  },

  catalogPage(page, category) {
    // 「全部」= 官网首页的卡片流（黄果原创 → 精选推荐 → 最近上新 → 热播短剧，
    // 按页面出现顺序去重）。以前是把 AI短剧/漫剧 + 20 个标签各拉 24 条拼起来，
    // 前 24 条永远是 AI短剧，和官网首页完全对不上，还一次并发 22 个请求。
    if (category === "") {
      if (page > 1) {
        return { items: [], hasMore: false };
      }
      try {
        const html = fetchPageHtml("/");
        const home = cardsFromHtml(html, "");
        if (home.length > 0) {
          return { items: home, hasMore: false };
        }
      } catch (error) {
        // 官网首页改版/解析不到卡片时，退回旧的分类聚合，别让用户白屏。
      }
      return aggregateCategories(page);
    }
    if (category === "original") {
      return originalCatalog(page);
    }
    const tagEntry = categories.find((entry) => entry.id === category);
    if (tagEntry && tagEntry.slug) {
      return tagCatalog(page, tagEntry);
    }
    let selected = categories;
    if (category !== "") {
      const found = categories.find((entry) => entry.id === category);
      if (found) {
        selected = [found];
      }
    }
    if (selected.length === categories.length) {
      return aggregateCategories(page);
    }
    let items = [];
    const failures = [];
    let more = false;
    for (const entry of selected) {
      let found = [];
      try {
        const path = entry.apiName
          ? "/api/videos/tag/" + encodeURIComponent(entry.apiName)
          : "/api/videos/category/" + encodeURIComponent(entry.id);
        const body = api(path + "?page=" + page + "&size=24");
        found = parseCards(body, siteBaseUrl + "/", entry.name);
      } catch (error) {
        failures.push(entry.name + ": " + error.message);
      }
      items = items.concat(found);
      more = more || found.length >= 24;
    }
    return { items, hasMore: more || failures.length > 0, warning: failures.join("\n") };
  },

  search(page, query) {
    query = query.trim();
    if (query === "" || byteLength(query) > 256) {
      throw new Error("黄果搜索关键词无效");
    }
    // 2026-12-19 实测：旧搜索接口 /api/search 默认是「综合」排序（老热剧优先），
    // 不支持 sort 参数；用户搜常见词总感觉翻来覆去都是老内容。官网搜索页有
    // 综合/最新/最热 三档（默认综合），App 搜索页没有排序切换，这里改走官网
    // 搜索页 SSR 的「最新」排序，搜出来的顺序跟官网点「最新」一致、新片靠前。
    // 请求形如 /search/video/<关键词>/?sort=new，翻页 /search/video/<关键词>/2/?sort=new。
    const encoded = encodeURIComponent(query);
    try {
      const path = "/search/video/" + encoded + "/" + (page > 1 ? page + "/" : "") + "?sort=new";
      const html = fetchPageHtml(path);
      if (html.indexOf("hg-search-page") >= 0) {
        const items = cardsFromHtml(html, "");
        let hasMore = false;
        const pages = parseInt(firstMatch(html, /data-pages="(\d+)"/), 10);
        if (Number.isFinite(pages) && pages > 0) {
          hasMore = page < pages;
        }
        return { items, hasMore };
      }
    } catch (error) {
      // 搜索页改版/解析失败时退回旧搜索接口，别让搜索直接报错。
    }
    const result = api("/api/search?" + encodeQuery({ q: query, page: String(page), size: String(searchPageSize) }));
    if (result !== null && !isRecord(result)) {
      throw dataShapeError("搜索结果类型不符");
    }
    const pagination = result === null ? null : result.pagination;
    if (pagination !== undefined && pagination !== null && (!isRecord(pagination) || !integerFields(pagination, ["pages"]))) {
      throw dataShapeError("分页字段类型不符");
    }
    const pages = isRecord(pagination) ? pagination.pages || 0 : 0;
    const items = parseCards(result === null ? null : result.items, siteBaseUrl + "/", "");
    return { items, hasMore: page < pages };
  },

  detail(sourceId) {
    sourceId = sourceId.trim().replace(/^\/+|\/+$/g, "");
    if (sourceId.startsWith("detail/")) {
      sourceId = sourceId.slice("detail/".length);
    }
    if (!sourceIdPattern.test(sourceId)) {
      throw new Error("无效的黄果剧集 ID");
    }
    const detail = api("/api/videos/" + encodeURIComponent(sourceId));
    if (detail !== null && !isRecord(detail)) {
      throw dataShapeError("详情类型不符");
    }
    const drama = detail === null ? null : dramaFromMap(detail, siteBaseUrl + "/", "");
    if (drama === null || drama.sourceId !== sourceId) {
      throw new Error("黄果详情与请求剧集不符");
    }
    const rows = Array.isArray(detail.episodes) ? detail.episodes : [];
    let chapters = [];
    for (const value of rows) {
      const row = isRecord(value) ? value : null;
      const episode = atoi(mapString(row, "ep_num"));
      if (!(episode >= 1)) {
        continue;
      }
      chapters.push(chapterOf(sourceId, episode, mapString(row, "title")));
    }
    if (rows.length === 0) {
      chapters.push(chapterOf(sourceId, 1, drama.title.trim() !== "" ? drama.title : "短剧"));
    }
    chapters = uniqueChapters(sortChapters(chapters));
    return { drama, chapters };
  },

  resolveMedia(task) {
    const dramaId = task.dramaId.trim();
    const separator = dramaId.indexOf(":");
    const sourceId = separator < 0 ? "" : dramaId.slice(separator + 1).trim();
    if (separator < 0 || sourceId === "") {
      throw new Error("黄果剧集信息无效");
    }
    const address = playUrl(sourceId, chapterEpisode(task.chapter, task.index));
    return host.finishMedia({ url: address, referer: firstNonEmpty(task.chapter.referer || "", siteBaseUrl + "/") });
  },

  rankingPage(boardId, page) {
    const board = rankingBoards[boardId];
    if (!board) {
      throw new Error("未知的黄果榜单");
    }
    if (page !== 1) {
      throw new Error("该榜单只有一页");
    }
    const ranking = api("/api/ranks/" + board.path);
    if (ranking !== null && !isRecord(ranking)) {
      throw dataShapeError("榜单类型不符");
    }
    const rows = ranking === null || ranking.items === undefined || ranking.items === null ? [] : ranking.items;
    if (!Array.isArray(rows)) {
      throw dataShapeError("榜单类型不符");
    }
    try {
      return parseRanking(rows, siteBaseUrl + "/");
    } catch (error) {
      throw new Error(board.name + ": " + error.message);
    }
  },
};
