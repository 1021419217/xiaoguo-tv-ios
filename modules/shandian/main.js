/*
 * 闪电资源（sdzyapi.com）站源模块 · 小果影视 模块 API 1
 *
 * 单源模块：只走闪电 MacCMS 采集接口，保留闪电全部 53 个分类。
 *   API     https://sdzyapi.com/api.php/provide/vod/?ac=detail[&t=分类][&ids=ID][&pg=N]
 *   封面     shandianpic.vip（接口直给绝对 URL）
 *   播放     *.qqqrst.com 的 m3u8 直链，内联在 vod_play_url 里
 *
 * 闪电官方不支持关键词搜索（wd 参数直接返回「暂不支持搜索」），故本模块不开放搜索。
 * vod_total 实测恒为 0，集数只能从 vod_play_url 的分集数解析。
 * 模块函数必须同步。
 */

var SITE = 'https://sdzyapi.com';
var API = SITE + '/api.php/provide/vod/';
var UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
var CHANNEL = '闪电资源';
var PAGE_SIZE = 20;

/* 分类：按需求精简，只保留以下 33 类；sid 即闪电 type_id，顺序不动 */
var CATEGORIES = [
    { id: 'all',        name: '全部',        sid: '' },
    { id: 'dongzuo',    name: '动作片',      sid: '6' },
    { id: 'xiju',       name: '喜剧片',      sid: '7' },
    { id: 'aiqing',     name: '爱情片',      sid: '8' },
    { id: 'kehuan',     name: '科幻片',      sid: '9' },
    { id: 'juqing',     name: '剧情片',      sid: '11' },
    { id: 'zhanzheng',  name: '战争片',      sid: '12' },
    { id: 'guochan',    name: '国产剧',      sid: '13' },
    { id: 'oumei',      name: '欧美剧',      sid: '14' },
    { id: 'hanju',      name: '韩剧',        sid: '15' },
    { id: 'riju',       name: '日剧',        sid: '16' },
    { id: 'gangju',     name: '港剧',        sid: '17' },
    { id: 'taiju',      name: '台剧',        sid: '18' },
    { id: 'jilu',       name: '纪录片',      sid: '20' },
    { id: 'haiwai',     name: '海外剧',      sid: '23' },
    { id: 'daluzy',     name: '大陆综艺',    sid: '25' },
    { id: 'gtsanji',    name: '港台三级',    sid: '56' },
    { id: 'hglunli',    name: '韩国伦理',    sid: '57' },
    { id: 'xflunli',    name: '西方伦理',    sid: '58' },
    { id: 'rblunli',    name: '日本伦理',    sid: '59' },
    { id: 'xiezhen',    name: '写真热舞',    sid: '61' },
    { id: 'k4',         name: '4K电影',      sid: '62' },
    { id: 'shaoshi',    name: '邵氏电影',    sid: '70' },
    { id: 'netflixtv',  name: 'Netflix自制剧', sid: '72' }
];

function textOf(value) {
    if (value === null || value === undefined) return '';
    return String(value).replace(/^\s+|\s+$/g, '');
}

function intOf(value) {
    var parsed = parseInt(value, 10);
    return isNaN(parsed) ? 0 : parsed;
}

function stripHtml(value) {
    var text = String(value === null || value === undefined ? '' : value);
    text = text.replace(/<br\s*\/?>/gi, '\n');
    text = text.replace(/<[^>]*>/g, '');
    text = text.replace(/&nbsp;/gi, ' ')
        .replace(/&amp;/gi, '&').replace(/&quot;/gi, '"').replace(/&#39;/gi, "'")
        .replace(/&lt;/gi, '<').replace(/&gt;/gi, '>');
    text = text.replace(/\n{3,}/g, '\n\n');
    return text.replace(/^\s+|\s+$/g, '');
}

function cleanTitle(value) {
    var title = stripHtml(value);
    title = title.replace(/\.(mp4|mkv|avi|rmvb)$/i, '');
    return textOf(title) || '未命名';
}

function absolute(url) {
    var value = textOf(url);
    if (!value) return '';
    if (/^https?:\/\//i.test(value)) return value;
    if (value.indexOf('//') === 0) return 'https:' + value;
    return SITE + (value.charAt(0) === '/' ? value : '/' + value);
}

/* ---------- 请求（带 http/https 双协议兜底） ---------- */

function fetchJsonOnce(url) {
    var response = null;
    try {
        response = host.fetch({
            method: 'GET',
            url: url,
            headers: {
                'User-Agent': UA,
                'Accept': 'application/json, text/plain, */*',
                'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
                'Referer': SITE + '/'
            },
            timeoutMs: 12000,
            followRedirects: true,
            anyStatus: true,
            limit: 4194304
        });
    } catch (e) {
        return { ok: false, status: 0 };
    }
    if (!response || response.blocked) return { ok: false, status: 0 };
    if (response.status < 200 || response.status >= 300) return { ok: false, status: response.status };
    var body = String(response.body === null || response.body === undefined ? '' : response.body);
    if (!body) return { ok: false, status: response.status };
    try {
        return { ok: true, data: JSON.parse(body), status: response.status };
    } catch (e) {
        return { ok: false, status: response.status };
    }
}

function fetchJson(url) {
    var first = fetchJsonOnce(url);
    if (first.ok) return first;
    var alt = '';
    if (url.indexOf('https://') === 0) alt = 'http://' + url.substring(8);
    else if (url.indexOf('http://') === 0) alt = 'https://' + url.substring(7);
    if (alt) {
        var second = fetchJsonOnce(alt);
        if (second.ok) return second;
    }
    return first;
}

function listUrl(page, typeId) {
    var url = API + '?ac=detail&pg=' + page;
    if (typeId) url += '&t=' + typeId;
    return url;
}

function detailUrl(vodId) {
    return API + '?ac=detail&ids=' + encodeURIComponent(vodId);
}

/* ---------- 数据转换：字段按铁律，拿不到的不硬造 ---------- */

function itemOf(raw, idSuffix) {
    var vodId = textOf(raw.vod_id);
    var title = cleanTitle(raw.vod_name);
    var cover = absolute(raw.vod_pic);
    var intro = stripHtml(raw.vod_content || raw.vod_blurb);
    var sourceId = 'sd:' + vodId + (idSuffix ? '~' + idSuffix : '');

    var item = {
        id: host.dramaId(sourceId),
        source: host.source,
        sourceId: sourceId,
        title: title,
        name: title,
        cover: cover,
        coverUrl: cover,
        image: cover,
        desc: intro,
        intro: intro,
        channelName: CHANNEL,
        category: textOf(raw.type_name),
        categoryName: textOf(raw.type_name),
        badge: textOf(raw.vod_remarks)
    };

    /* 演员：MacCMS vod_actor 是逗号分隔字符串，挂 drama.actors（铁律要求） */
    var actors = textOf(raw.vod_actor);
    if (actors) {
        var names = actors.split(/[,，\/]/)
            .map(function (n) { return textOf(n); })
            .filter(function (n) { return !!n; })
            .slice(0, 20);
        if (names.length) item.actors = names;
    }

    /* 导演：站上有真实值就填 author，不硬写空串 */
    var director = textOf(raw.vod_director);
    if (director) {
        item.author = director.split(/[,，\/]/)[0];
    }

    /* 标签：分类/地区/语言/年份，都是站点真实字段 */
    var tags = [];
    [textOf(raw.type_name), textOf(raw.vod_area), textOf(raw.vod_lang), textOf(raw.vod_year)]
        .forEach(function (t) { if (t && tags.indexOf(t) < 0) tags.push(t); });
    if (tags.length) item.tags = tags;

    /* 上映/更新：优先 vod_pubdate，其次 vod_time（站点真实入库时间） */
    var date = textOf(raw.vod_pubdate) || textOf(raw.vod_time);
    if (date) item.onlineDate = date;

    var score = textOf(raw.vod_score);
    if (score && score !== '0.0') item.score = score;

    /* 集数：MacCMS 的 vod_total 实测恒为 0，不能用；由播放串解析后覆盖 */
    return item;
}

/* ---------- 「全部」：只出保留分类的片 ---------- */
/*
 * App 自带的「全部」传空 category，categoryOf 落到 CATEGORIES[0]（sid 为空）。
 * 站点全站最新里混着已被删掉的分类（恐怖片/篮球/动漫…），所以按保留分类的
 * type_id 过滤后再吐给 App，删掉的分类的片不再出现在「全部」里。
 *
 * 分页换算：逻辑页 N 需要累计 N*20 条过滤后的数据。实测命中率约 48%，
 * 一页通常要拉 2 个原始页。为免翻页越翻越慢，用 host 缓存保存
 * 「已扫描到第几原始页 + 尚未消费的条目」，顺序翻页时只补拉缺的那几页。
 */
var ALL_CACHE_KEY = 'sd:all:v1';
var ALL_CACHE_TTL = 600000;
var ALL_MAX_FETCH = 12;

function keepSids() {
    var set = {};
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].sid) set[CATEGORIES[i].sid] = 1;
    }
    return set;
}

function readAllState() {
    var raw = '';
    try { raw = host.cacheGet(ALL_CACHE_KEY) || ''; } catch (e) { raw = ''; }
    if (raw) {
        try {
            var st = JSON.parse(raw);
            if (st && typeof st.base === 'number' && typeof st.scanned === 'number' && st.pool instanceof Array) {
                if (typeof st.pagecount !== 'number') st.pagecount = 0;
                return st;
            }
        } catch (e) { /* 缓存坏了就重建 */ }
    }
    return { base: 0, scanned: 0, pagecount: 0, pool: [] };
}

function writeAllState(state) {
    try { host.cacheSet(ALL_CACHE_KEY, JSON.stringify(state), ALL_CACHE_TTL); } catch (e) { /* 写缓存失败不影响出数据 */ }
}

function catalogAllPage(page) {
    var start = (page - 1) * PAGE_SIZE;
    var end = page * PAGE_SIZE;
    var state = readAllState();
    /* 跳页（下拉刷新回第 1 页、或直接跳页）时缓存对不上，从头重建 */
    if (start !== state.base) state = { base: 0, scanned: 0, pagecount: 0, pool: [] };

    var keep = keepSids();
    var pagecount = intOf(state.pagecount);
    var guard = 0;
    while (state.base + state.pool.length < end && guard < ALL_MAX_FETCH) {
        var next = state.scanned + 1;
        if (pagecount > 0 && next > pagecount) break;
        var result = fetchJson(listUrl(next, ''));
        if (!result.ok || !result.data) break;
        var list = result.data.list || [];
        pagecount = intOf(result.data.pagecount);
        state.pagecount = pagecount;
        if (!list.length) {
            state.pagecount = next - 1;
            pagecount = next - 1;
            break;
        }
        state.scanned = next;
        for (var i = 0; i < list.length; i++) {
            var raw = list[i];
            if (!raw) continue;
            if (!keep[textOf(raw.type_id)]) continue;
            state.pool.push(itemOf(raw, ''));
        }
        guard++;
        if (pagecount > 0 && next >= pagecount) break;
    }

    var offset = start - state.base;
    var items = state.pool.slice(offset, offset + PAGE_SIZE);
    var total = state.base + state.pool.length;
    var exhausted = pagecount > 0 ? state.scanned >= pagecount : total <= end;
    var hasMore = total > end || !exhausted;

    /* 丢弃已消费的条目，避免缓存越滚越大 */
    if (items.length === PAGE_SIZE) {
        state.base += PAGE_SIZE;
        state.pool = state.pool.slice(PAGE_SIZE);
    }
    writeAllState(state);

    if (!items.length) {
        if (page > 1 || exhausted) return { items: [], hasMore: false };
        throw new Error('闪电该分类暂时没有内容');
    }
    return { items: items, hasMore: hasMore };
}

function pageOf(payload, page) {
    var items = [];
    var list = payload && payload.list ? payload.list : [];
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].vod_id !== undefined && list[i].vod_id !== null) {
            items.push(itemOf(list[i], ''));
        }
    }
    var pagecount = intOf(payload ? payload.pagecount : 0);
    var hasMore = pagecount > 0 ? page < pagecount : list.length >= PAGE_SIZE;
    return { items: items, hasMore: hasMore };
}

/* ---------- 播放：解析 vod_play_from / vod_play_url 分集 ---------- */

function parsePlay(raw) {
    var froms = textOf(raw.vod_play_from).split('$$$');
    var urls = textOf(raw.vod_play_url).split('$$$');
    var groups = [];
    var i, j;
    for (i = 0; i < urls.length; i++) {
        var segment = textOf(urls[i]);
        if (!segment) continue;
        var parts = segment.split('#');
        var eps = [];
        for (j = 0; j < parts.length; j++) {
            var part = textOf(parts[j]);
            if (!part) continue;
            var at = part.indexOf('$');
            var name, url;
            if (at < 0) {
                name = '第' + (j + 1) + '集';
                url = part;
            } else {
                name = textOf(part.substring(0, at));
                url = textOf(part.substring(at + 1));
            }
            if (!url) continue;
            if (!name) name = '第' + (j + 1) + '集';
            eps.push({ name: name, url: url });
        }
        if (eps.length) {
            groups.push({ from: textOf(froms[i]) || ('线路' + (i + 1)), eps: eps });
        }
    }
    return groups;
}

function rankUrl(url) {
    if (/\.m3u8(\?|#|$)/i.test(url)) return 0;
    if (/\.mp4(\?|#|$)/i.test(url)) return 1;
    if (/\/play\//i.test(url)) return 2;
    return 3;
}

function normalizeUrl(url) {
    var value = textOf(url);
    if (!value) return '';
    if (/\.m3u8(\?|#|$)/i.test(value) || /\.mp4(\?|#|$)/i.test(value)) return value;
    if (/\/play\//i.test(value)) return value.replace(/\/+$/, '') + '/index.m3u8';
    return value;
}

function episodeAt(eps, name, index) {
    var i;
    for (i = 0; i < eps.length; i++) {
        if (eps[i].name === name) return eps[i];
    }
    return index < eps.length ? eps[index] : null;
}

/* MacCMS 电影常用清晰度名当「集」（HD / 4K / 标清），并非真分集。
   真分集名特征：第N集 / 含「集」/ EPxx / 纯数字序号。 */
function looksLikeEpisode(name) {
    var v = textOf(name);
    if (!v) return false;
    return /第\s*\d+\s*集/.test(v) || /集$/.test(v) || /^EP\s*\d+$/i.test(v) || /^\d{1,4}$/.test(v);
}

/* 在某线路里找同名分集，再跨线路按序号对齐，挑出这一集的候选直链 */
function candidateUrls(groups, name, index) {
    var seen = {};
    var candidates = [];
    for (var i = 0; i < groups.length; i++) {
        var eps = groups[i].eps;
        var found = null;
        var j;
        for (j = 0; j < eps.length; j++) {
            if (eps[j].name === name) { found = eps[j]; break; }
        }
        if (!found) found = episodeAt(eps, name, index);
        if (!found) continue;
        var url = normalizeUrl(found.url);
        if (!url || seen[url]) continue;
        seen[url] = 1;
        candidates.push(url);
    }
    candidates.sort(function (a, b) { return rankUrl(a) - rankUrl(b); });
    return candidates;
}

/* 探测线路是否真能出流：ok / bad / unknown（清单未放行，按可信处理） */
function probeMedia(url) {
    var response = null;
    try {
        response = host.fetch({
            method: 'GET',
            url: url,
            headers: { 'User-Agent': UA, 'Referer': SITE + '/' },
            timeoutMs: 8000,
            followRedirects: true,
            anyStatus: true,
            limit: 1024
        });
    } catch (e) {
        return 'unknown';
    }
    if (!response || response.blocked) return 'unknown';
    if (response.status < 200 || response.status >= 300) return 'bad';
    var body = String(response.body === null || response.body === undefined ? '' : response.body);
    if (!body) return 'unknown';
    if (body.indexOf('#EXTM3U') >= 0) return 'ok';
    if (body.indexOf('ftyp') >= 0) return 'ok';
    if (body.charAt(0) === '<') return 'bad';
    return 'unknown';
}

function loadDetail(vodId) {
    var result = fetchJson(detailUrl(vodId));
    if (!result.ok || !result.data) return null;
    var list = result.data.list || [];
    return list.length ? list[0] : null;
}

/* sourceId 形如 sd:123~标题 */
function parseSourceId(sourceId) {
    var value = textOf(sourceId);
    var match = value.match(/^sd:(\d+)(?:~(.*))?$/);
    if (!match) return null;
    var title = '';
    if (match[2]) {
        try { title = decodeURIComponent(match[2]); } catch (e) { title = match[2]; }
    }
    return { vodId: match[1], title: title };
}

/* pageUrl 形如 API?ac=detail&ids=123&ep=0&vt=标题 */
function parseChapterUrl(pageUrl) {
    var value = textOf(pageUrl);
    if (!value) return null;
    var ids = value.match(/[?&]ids=(\d+)/);
    var ep = value.match(/[?&]ep=(\d+)/);
    var title = value.match(/[?&]vt=([^&]+)/);
    if (!ids) return null;
    var dramaTitle = '';
    if (title) {
        try { dramaTitle = decodeURIComponent(title[1]); } catch (e) { dramaTitle = ''; }
    }
    return { vodId: ids[1], epIndex: ep ? intOf(ep[1]) : 0, title: dramaTitle };
}

function categoryOf(category) {
    var id = textOf(category);
    if (id.indexOf('tag:') === 0) id = id.slice(4);
    if (!id) return CATEGORIES[0];
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === id) return CATEGORIES[i];
    }
    return null;
}

/* ---------- 模块接口 ---------- */

module.exports = {
    validCategory: function (category) {
        return categoryOf(category) !== null;
    },

    categories: function () {
        var list = [];
        for (var i = 0; i < CATEGORIES.length; i++) {
            // 'all' 只作为内部兜底（App 顶部自带的「全部」传空 category 时用），
            // 不再暴露给分类栏，否则会和 App 自带的「全部」重复显示两个。
            if (CATEGORIES[i].id === 'all') continue;
            // tag: 开关：App 见到 tag: 分类就不再从本地剧库追加旧分类（黄桃同款机制）。
            // 只对「写真热舞」这一个 id 加前缀，CATEGORIES 内部 id 不变，分类功能不受影响。
            // 1.0.5 起开关从已删除的「擦边短剧」迁到「写真热舞」。
            var outId = CATEGORIES[i].id === 'xiezhen' ? 'tag:xiezhen' : CATEGORIES[i].id;
            list.push({ id: outId, name: CATEGORIES[i].name });
        }
        return list;
    },

    catalogPage: function (page, category) {
        var current = intOf(page) || 1;
        var target = categoryOf(category);
        if (!target) throw new Error('没有这个分类：' + category);
        /* 「全部」（sid 为空）按保留分类过滤，站点上已删分类的片不再出现 */
        if (!target.sid) return catalogAllPage(current);

        var result = fetchJson(listUrl(current, target.sid));
        if (!result.ok || !result.data) throw new Error('闪电列表加载失败，请稍后重试');
        var list = result.data.list || [];
        if (!list.length) {
            var pagecount = intOf(result.data.pagecount);
            if (current > 1 && pagecount > 0 && current > pagecount) {
                return { items: [], hasMore: false };
            }
            throw new Error('闪电该分类暂时没有内容');
        }
        return pageOf(result.data, current);
    },

    /* 闪电官方不支持 wd 搜索，保留接口但返回空，不误导 App */
    search: function (page, query) {
        return { items: [], hasMore: false };
    },

    detail: function (sourceId) {
        var ref = parseSourceId(sourceId);
        if (!ref) throw new Error('片源信息异常，请返回重新进入');

        var raw = loadDetail(ref.vodId);
        if (!raw) throw new Error('闪电详情加载失败，请稍后重试');
        var groups = parsePlay(raw);
        if (!groups.length) throw new Error('这部片子暂无播放资源');

        /* 取分集最多的线路作为基准 */
        var base = groups[0];
        for (var g = 1; g < groups.length; g++) {
            if (groups[g].eps.length > base.eps.length) base = groups[g];
        }

        var drama = itemOf(raw, encodeURIComponent(ref.title || textOf(raw.vod_name)));
        var chapters = [];
        var vt = encodeURIComponent(drama.title);
        var movieLike = false;
        for (var q = 0; q < base.eps.length; q++) {
            if (!looksLikeEpisode(base.eps[q].name)) { movieLike = true; break; }
        }

        if (movieLike) {
            /* 电影：分集名是 HD / 4K 这类清晰度标签，合并成 1 集正片，多线路择优 */
            var pool = [];
            for (var pg = 0; pg < groups.length; pg++) {
                for (var pe = 0; pe < groups[pg].eps.length; pe++) {
                    var pu = normalizeUrl(groups[pg].eps[pe].url);
                    if (pu && pool.indexOf(pu) < 0) pool.push(pu);
                }
            }
            pool.sort(function (a, b) { return rankUrl(a) - rankUrl(b); });
            chapters.push({
                id: host.chapterId('sd:' + textOf(raw.vod_id), '0'),
                source: host.source,
                title: '正片',
                currentEpisode: 1,
                videoUrl: pool.length ? pool[0] : normalizeUrl(base.eps[0].url),
                pageUrl: API + '?ac=detail&ids=' + raw.vod_id + '&ep=0&vt=' + vt,
                referer: SITE + '/'
            });
        } else {
            /* 真·分集剧：第N集序列 */
            for (var k = 0; k < base.eps.length; k++) {
                var ep = base.eps[k];
                var candidates = candidateUrls(groups, ep.name, k);
                var best = candidates.length ? candidates[0] : normalizeUrl(ep.url);
                chapters.push({
                    id: host.chapterId('sd:' + textOf(raw.vod_id), String(k)),
                    source: host.source,
                    title: ep.name,
                    currentEpisode: k + 1,
                    videoUrl: best,
                    pageUrl: API + '?ac=detail&ids=' + raw.vod_id + '&ep=' + k + '&vt=' + vt,
                    referer: SITE + '/'
                });
            }
        }
        if (!chapters.length) throw new Error('这部片子暂无播放资源');

        /* 集数必须由播放串解析得来：vod_total 实测恒为 0，不可用 */
        drama.totalEpisode = chapters.length;
        drama.chapterCount = chapters.length;
        drama.remark = '全' + chapters.length + '集';

        return { drama: drama, chapters: chapters };
    },

    resolveMedia: function (task) {
        var chapter = task && task.chapter ? task.chapter : {};
        var info = parseChapterUrl(chapter.pageUrl);
        if (!info) {
            var direct = textOf(chapter.videoUrl);
            if (direct) {
                return host.prepareWebMedia({
                    url: direct,
                    referer: SITE + '/',
                    quality: 0,
                    credentials: { referer: SITE + '/', origin: SITE, userAgent: UA }
                }, CHANNEL);
            }
            throw new Error('无法识别这一集，请返回重新进入');
        }

        /* 重抓详情，避开直链过期 */
        var raw = loadDetail(info.vodId);
        var groups = raw ? parsePlay(raw) : [];
        var candidates = groups.length ? candidateUrls(groups, info.title, info.epIndex) : [];
        if (!candidates.length) {
            var direct2 = textOf(chapter.videoUrl);
            if (direct2) candidates = [direct2];
        }
        if (!candidates.length) throw new Error('这一集暂时没有可播放的线路');

        var chosen = '';
        var limit = candidates.length < 3 ? candidates.length : 3;
        for (var c = 0; c < limit; c++) {
            var state = probeMedia(candidates[c]);
            if (state === 'ok' || state === 'unknown') { chosen = candidates[c]; break; }
        }
        if (!chosen) chosen = candidates[0];

        return host.prepareWebMedia({
            url: chosen,
            referer: SITE + '/',
            quality: 0,
            credentials: { referer: SITE + '/', origin: SITE, userAgent: UA }
        }, CHANNEL);
    }
};
