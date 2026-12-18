// 18J.TV · 小果影视模块 API 1（由阅读书源转换，类别同原源）
// 列表两种卡片：普通视频 .main_list li（/v/{id}-1-1/）+ 短剧 dr-card（/voddetail/{id}/，多集）
// 域名池：18td.life / 18j.tv 两个镜像详情页均实测 200 且标题为具体片名（非跳转首页）。
// fetchHtml 逐个尝试，任一返回正常页面即用；全部失败才报错。
const SITES = ["https://18td.life", "https://18j.tv"];
let activeSite = SITES[0];
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
const CATEGORIES = [{"id": "label:hot:by:time", "name": "最新", "path": "/label/hot/by/time/"}, {"id": "label:hot:by:hits_day", "name": "日榜", "path": "/label/hot/by/hits_day/"}, {"id": "label:hot:by:hits_week", "name": "周榜", "path": "/label/hot/by/hits_week/"}, {"id": "label:hot:by:hits_month", "name": "月榜", "path": "/label/hot/by/hits_month/"}, {"id": "label:hot:by:up_day", "name": "今日点赞", "path": "/label/hot/by/up_day/"}, {"id": "label:hot:by:up_week", "name": "本周好评", "path": "/label/hot/by/up_week/"}, {"id": "t:9", "name": "成人AI", "path": "/t/9/"}, {"id": "t:1", "name": "国产", "path": "/t/1/"}, {"id": "t:2", "name": "日韩", "path": "/t/2/"}, {"id": "t:3", "name": "欧美", "path": "/t/3/"}, {"id": "t:4", "name": "伦理", "path": "/t/4/"}, {"id": "t:6", "name": "另类", "path": "/t/6/"}, {"id": "t:36", "name": "AI短剧", "path": "/t/36/"}, {"id": "t:37", "name": "明星脸", "path": "/t/37/"}, {"id": "t:46", "name": "成人漫剧", "path": "/t/46/"}, {"id": "t:11", "name": "国产自拍", "path": "/t/11/"}, {"id": "t:14", "name": "乱伦系列", "path": "/t/14/"}, {"id": "t:15", "name": "国产AV", "path": "/t/15/"}, {"id": "t:16", "name": "福利姬", "path": "/t/16/"}, {"id": "t:18", "name": "成人主播", "path": "/t/18/"}, {"id": "t:20", "name": "JAV自拍", "path": "/t/20/"}, {"id": "t:21", "name": "中文字幕", "path": "/t/21/"}, {"id": "t:22", "name": "JAV无码", "path": "/t/22/"}, {"id": "t:23", "name": "AV解说", "path": "/t/23/"}, {"id": "t:24", "name": "欧美大片", "path": "/t/24/"}, {"id": "t:25", "name": "黑人专区", "path": "/t/25/"}, {"id": "t:26", "name": "留学生", "path": "/t/26/"}, {"id": "t:27", "name": "港台三级", "path": "/t/27/"}, {"id": "t:28", "name": "日韩三级", "path": "/t/28/"}, {"id": "t:29", "name": "欧美三级", "path": "/t/29/"}, {"id": "t:32", "name": "男同GAY", "path": "/t/32/"}, {"id": "t:33", "name": "女同百合", "path": "/t/33/"}, {"id": "t:34", "name": "伪娘", "path": "/t/34/"}, {"id": "t:35", "name": "SM重口", "path": "/t/35/"}, {"id": "t:45", "name": "东南亚", "path": "/t/45/"}, {"id": "t:51", "name": "东南亚三级", "path": "/t/51/"}];

function text(v, max) {
  const s = String(v === undefined || v === null ? "" : v).trim();
  if (!max || s.length <= max) return s;
  return Array.from(s).slice(0, max).join("");
}
function decode(s) {
  return String(s || "")
    .replace(/&nbsp;/gi, " ").replace(/&amp;/gi, "&")
    .replace(/&lt;/gi, "<").replace(/&gt;/gi, ">")
    .replace(/&quot;/gi, '"').replace(/&#0?39;/gi, "'")
    .replace(/&#(\d+);/g, (m, n) => { try { return String.fromCharCode(parseInt(n, 10)); } catch (e) { return m; } });
}
function clean(html) {
  return decode(String(html || "").replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<style[\s\S]*?<\/style>/gi, " ").replace(/<[^>]+>/g, ""))
    .replace(/\s+/g, " ").trim();
}
function attr(tag, name) {
  const m = String(tag || "").match(new RegExp(name + '\\s*=\\s*"([^"]*)"', "i")) ||
            String(tag || "").match(new RegExp(name + "\\s*=\\s*'([^']*)'", "i"));
  return m ? decode(m[1]) : "";
}
function og(html, prop) {
  const m = String(html).match(new RegExp('property="og:' + prop + '"\\s+content="([^"]*)"', "i")) ||
            String(html).match(new RegExp('content="([^"]*)"\\s+property="og:' + prop + '"', "i"));
  return m ? decode(m[1]) : "";
}

function fetchHtml(path) {
  // 绝对 URL（如详情里回传的 m3u8 地址）不拼域名；其余按域名池逐个尝试。
  if (path.indexOf("http") === 0) {
    const res = host.fetch({
      url: path, anyStatus: true, followRedirects: true, timeoutMs: 25000,
      headers: { "User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9",
        Accept: "text/html,*/*;q=0.8", Referer: activeSite + "/" },
    });
    const status = Number(res.status || 0);
    if (status >= 400) throw new Error("18J.TV 请求失败：HTTP " + status);
    return String(res.body || "");
  }
  const order = [activeSite].concat(SITES.filter((s) => s !== activeSite));
  let lastErr = "";
  for (let i = 0; i < order.length; i++) {
    const site = order[i];
    try {
      const res = host.fetch({
        url: site + path, anyStatus: true, followRedirects: true, timeoutMs: 25000,
        headers: { "User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9",
          Accept: "text/html,*/*;q=0.8", Referer: site + "/" },
      });
      const status = Number(res.status || 0);
      const body = String(res.body || "");
      if (status >= 400 || !body) { lastErr = "HTTP " + status; continue; }
      if (site !== activeSite) activeSite = site;
      return body;
    } catch (e) { lastErr = String(e && e.message ? e.message : e); }
  }
  throw new Error("18J.TV 所有镜像请求失败：" + (lastErr || "无响应"));
}
function abs(u) {
  const s = text(u, 4096);
  if (!s) return "";
  if (s.indexOf("http") === 0) return s;
  return activeSite + (s.charAt(0) === "/" ? s : "/" + s);
}
function parseList(html) {
  const items = [], seen = {};
  // 短剧卡片
  const drChunks = String(html).split(/<li[^>]*class="[^"]*dr-card[^"]*"/i);
  for (let i = 1; i < drChunks.length; i++) {
    const c = drChunks[i];
    const link = c.match(/href="\/voddetail\/(\d+)\/?"/i);
    if (!link) continue;
    const sourceId = "s:" + link[1];
    if (seen[sourceId]) continue;
    seen[sourceId] = 1;
    const img = c.match(/<img[^>]*>/i);
    const nameM = c.match(/dr-card__name"[^>]*>([\s\S]*?)<\/a>/i);
    const rmM = c.match(/dr-card__rm"[^>]*>([\s\S]*?)<\//i);
    const tagLinks = c.match(/dr-card__tags"[\s\S]*?<\/p>/i);
    const tags = [];
    if (tagLinks) {
      const re = /<a[^>]*>([\s\S]*?)<\/a>/gi; let tm;
      while ((tm = re.exec(tagLinks[0])) !== null && tags.length < 8) tags.push(clean(tm[1]));
    }
    const title = nameM ? clean(nameM[1]) : sourceId;
    items.push({
      id: host.dramaId(sourceId), source: host.source, sourceId,
      title, name: title, desc: rmM ? clean(rmM[1]) : "", intro: rmM ? clean(rmM[1]) : "",
      cover: img ? abs(attr(img[0], "src")) : "",
      coverUrl: img ? abs(attr(img[0], "src")) : "", tags, channelName: "18J.TV",
    });
  }
  // 普通视频卡片
  const chunks = String(html).split(/<div[^>]*class="box"/i);
  for (let i = 1; i < chunks.length; i++) {
    const c = chunks[i];
    const link = c.match(/href="\/v\/(\d+)-\d+-\d+\/?"/i);
    if (!link) continue;
    const sourceId = "v:" + link[1];
    if (seen[sourceId]) continue;
    seen[sourceId] = 1;
    const img = c.match(/vodlist_img"[\s\S]{0,300}?<img[^>]*>/i);
    const imgTag = img ? img[0].match(/<img[^>]*>/i) : c.match(/<img[^>]*>/i);
    const spanM = c.match(/vodlist_img"[\s\S]{0,600}?<span[^>]*>([\s\S]*?)<\/span>/i);
    const titleM = c.match(/<h3[^>]*class="[^"]*title[^"]*"[^>]*>([\s\S]*?)<\/h3>/i);
    const subM = c.match(/class="sub"[^>]*>([\s\S]*?)<\/div>/i);
    const title = titleM ? clean(titleM[1]) : sourceId;
    const kind = spanM ? clean(spanM[1]) : "";
    const date = coverDate(imgTag ? attr(imgTag[0], "src") : "");
    const cover = imgTag ? abs(attr(imgTag[0], "src")) : "";
    const sub = subM ? clean(subM[1]) : kind;
    items.push({
      id: host.dramaId(sourceId), source: host.source, sourceId,
      title, name: title,
      desc: (date ? date + " · " : "") + sub,
      intro: (date ? date + " · " : "") + sub,
      remark: date, badge: date,
      cover, coverUrl: cover,
      onlineDate: date,
      tags: kind ? [kind] : [], channelName: "18J.TV",
      totalEpisode: 1, episodeCount: 1,
    });
  }
  return items;
}
function coverDate(url) {
  const m = String(url || "").match(/\/videos\/(\d{4})(\d{2})\/(\d{2})\//);
  return m ? m[1] + "-" + m[2] + "-" + m[3] : "";
}
function publishDate(html) {
  const m = String(html).match(/"(?:datePublished|uploadDate|dateModified)"\s*:\s*"(\d{4}-\d{2}-\d{2})/);
  return m ? m[1] : "";
}
function categories() { return CATEGORIES.map((c) => ({ id: c.id, name: c.name })); }
function validCategory(category) {
  return category === "" || CATEGORIES.some((c) => c.id === category);
}
function catalogPage(page, category) {
  const chosen = CATEGORIES.filter((c) => c.id === category)[0] || CATEGORIES[0];
  const p = Math.max(1, Number(page) || 1);
  const items = chosen.search
    ? parseList(fetchHtml("/s/?wd=" + encodeURIComponent(chosen.search) + "&page=" + p))
    : parseList(fetchHtml(chosen.path + "page/" + p + "/"));
  return { items, hasMore: !chosen.search && items.length >= 12 };
}
function search(page, query) {
  const q = text(query, 64);
  if (!q) return { items: [], hasMore: false };
  const p = Math.max(1, Number(page) || 1);
  if (p > 1) return { items: [], hasMore: false }; // 站内搜索只有一页
  const items = parseList(fetchHtml("/s/?wd=" + encodeURIComponent(q) + "&page=" + p));
  return { items, hasMore: false };
}
function chips(html) {
  const tags = [], seen = {};
  const re = /class="[^"]*(?:tag-link|dr-chip)[^"]*"[^>]*>([\s\S]*?)<\/a>/gi;
  let m;
  while ((m = re.exec(html)) !== null && tags.length < 16) {
    const t = clean(m[1]);
    if (t && !seen[t]) { seen[t] = 1; tags.push(t); }
  }
  return tags;
}
function detail(sourceId) {
  const raw = text(sourceId, 64);
  const m = raw.match(/^([sv]):(\d+)$/);
  if (!m) throw new Error("18J.TV 剧集标识无效");
  const kind = m[1], id = m[2];
  if (kind === "s") {
    const html = fetchHtml("/voddetail/" + id + "/");
    const titleM = html.match(/dr-h1"[^>]*>([\s\S]*?)<\/h1>/i);
    const descM = html.match(/dr-desc[^"]*"[^>]*>([\s\S]*?)<\/div>/i);
    const title = (titleM ? clean(titleM[1]) : "") || og(html, "title") || raw;
    const chapters = [], seen = {};
    const re = /<a[^>]*class="ep"[^>]*href="(\/v\/(\d+-\d+-(\d+))\/?)"/gi;
    let em;
    while ((em = re.exec(html)) !== null) {
      if (seen[em[2]]) continue;
      seen[em[2]] = 1;
      const n = Number(em[3]) || chapters.length + 1;
      chapters.push({
        id: host.chapterId(raw, em[2]), source: host.source,
        title: "第" + n + "集", currentEpisode: n, pageUrl: activeSite + em[1],
      });
    }
    chapters.sort((a, b) => a.currentEpisode - b.currentEpisode);
    if (!chapters.length) throw new Error("18J.TV 该剧还没有可播放的分集");
    const desc = descM ? clean(descM[1]) : og(html, "description");
    return { drama: {
      id: host.dramaId(raw), source: host.source, sourceId: raw,
      title, name: title, desc, intro: desc,
      cover: og(html, "image"), coverUrl: og(html, "image"),
      tags: chips(html), channelName: "18J.TV",
      onlineDate: publishDate(html), remark: publishDate(html),
      totalEpisode: chapters.length, episodeCount: chapters.length,
    }, chapters };
  }
  const pagePath = "/v/" + id + "-1-1/";
  const html = fetchHtml(pagePath);
  const titleM = html.match(/play-title"[^>]*>([\s\S]*?)<\/h1>/i);
  const descM = html.match(/vod-desc"[^>]*>([\s\S]*?)<\/div>/i);
  const title = ((titleM ? clean(titleM[1]) : "") || og(html, "title") || raw)
    .replace(/\s*第\d+集\s*$/, "");
  const desc = descM ? clean(descM[1]) : og(html, "description");
  return { drama: {
    id: host.dramaId(raw), source: host.source, sourceId: raw,
    title, name: title, desc, intro: desc,
    cover: og(html, "image"), coverUrl: og(html, "image"),
    tags: chips(html), channelName: "18J.TV",
    onlineDate: publishDate(html), remark: publishDate(html),
    totalEpisode: 1, episodeCount: 1,
  }, chapters: [{
    id: host.chapterId(raw, id + "-1-1"), source: host.source,
    title: "正片", currentEpisode: 1, pageUrl: activeSite + pagePath,
  }] };
}
function resolveMedia(task) {
  const chapter = task.chapter || {};
  let pagePath = "";
  if (chapter.pageUrl) {
    const m = String(chapter.pageUrl).match(/(\/v\/\d+-\d+-\d+\/?)/);
    if (m) pagePath = m[1];
  }
  if (!pagePath) {
    const raw = String(chapter.id || "");
    const m = raw.match(/(\d+-\d+-\d+)$/);
    if (m) pagePath = "/v/" + m[1] + "/";
  }
  if (!pagePath) throw new Error("18J.TV 播放信息无效，请刷新详情");
  const html = fetchHtml(pagePath);
  const m = html.match(/const source\s*=\s*"([^"]+)"/) || html.match(/const source\s*=\s*'([^']+)'/) ||
    html.match(/"contentUrl"\s*:\s*"(https?:[^"]+\.m3u8[^"]*)"/) ||
    html.match(/"(https?:[^"]+\.m3u8[^"]*)"/);
  if (!m || m[1].indexOf("http") !== 0) throw new Error("18J.TV 没有拿到播放地址，换一条试试");
  const credentials = { origin: activeSite, referer: activeSite + pagePath, userAgent: UA };
  // 开头广告：正片前有一段 /stream/ 路径的短分片块，与正片以 DISCONTINUITY 分隔。
  // 自己切掉广告块再交播放器，不依赖 App 的 HLS 广告过滤设置。
  try {
    const got = host.fetchPlaylist({ url: m[1], referer: activeSite + pagePath, credentials });
    const cleaned = stripHeadAd(String(got.playlist || ""));
    if (cleaned) {
      return { url: got.url || m[1], playlist: cleaned,
        referer: activeSite + pagePath, credentials };
    }
  } catch (e) {}
  return host.prepareWebMedia({
    url: m[1], referer: activeSite + pagePath, credentials,
  }, "18J.TV");
}
function stripHeadAd(playlist) {
  const lines = playlist.split("\n");
  const disc = lines.findIndex((l) => l.trim() === "#EXT-X-DISCONTINUITY");
  if (disc < 0) return "";
  const head = lines.slice(0, disc);
  const headSegs = head.filter((l) => l.trim() && l.trim().charAt(0) !== "#");
  const restSegs = lines.slice(disc + 1).filter((l) => l.trim() && l.trim().charAt(0) !== "#");
  if (!headSegs.length || !restSegs.length) return "";
  const headDur = head.reduce((sum, l) => {
    const mm = l.match(/^#EXTINF:([\d.]+)/);
    return sum + (mm ? Number(mm[1]) : 0);
  }, 0);
  const headIsAd = headSegs.every((l) => l.includes("/stream/"));
  const restIsMain = restSegs.some((l) => l.includes("/videos/"));
  if (!headIsAd || !restIsMain || headDur > 60) return "";
  const header = head.filter((l) => l.trim().charAt(0) === "#" && !l.startsWith("#EXTINF"));
  return header.concat(lines.slice(disc + 1)).join("\n");
}
function needsExtraMetadata(drama) {
  return !drama.onlineDate || !drama.desc;
}
function extraMetadata(drama, sourceId) {
  const raw = text(sourceId || drama.sourceId, 64);
  const m = raw.match(/^([sv]):(\d+)$/);
  if (!m) return null;
  const html = fetchHtml(m[1] === "s" ? "/voddetail/" + m[2] + "/" : "/v/" + m[2] + "-1-1/");
  const patch = { id: drama.id, onlineDate: publishDate(html) };
  const desc = og(html, "description");
  if (desc && !drama.desc) { patch.desc = desc; patch.intro = desc; }
  return patch.onlineDate || patch.desc ? patch : null;
}
module.exports = { validCategory, categories, catalogPage, search, detail, resolveMedia, needsExtraMetadata, extraMetadata };
