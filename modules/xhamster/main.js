// xHamster 站源模块 - 小果影视 模块 API 1
// 播放源解密算法逆向自站点 xplayer.js（xplayerRev key + 混淆 PRNG 流解码）
// xHamster player-source decoder (reverse-engineered from xplayer.js)
var XH_DEC_Z, XH_DEC_R;
function xhInitDecoder(){
"use strict";let s=c,n=c,o=u();for(;;)try{if(parseInt(n(218))/1+parseInt(n(200))/2*(parseInt(n(185))/3)+-parseInt(n(212))/4*(-parseInt(n(199))/5)+parseInt(n(188))/6*(-parseInt(n(175))/7)+parseInt(n(170))/8*(parseInt(n(196))/9)+-parseInt(n(209))/10+parseInt(n(193))/11*(-parseInt(n(176))/12)===614743)break;o.push(o.shift())}catch(e){o.push(o.shift())}let r=JSON[s(156)](s(192)),a=(e,t)=>{let i={RlwQr:function(e,t){return e>>>t},bonmO:function(e,t){return e|t},eCUxT:function(e,t){return e<<t},OuiZL:function(e,t){return e-t}},n=31&t;return i[s(207)](i[s(202)](i[s(223)](e,n),e>>>i[s(179)](32,n)),0)},l=(e,t)=>{let i={BrRwI:function(e,t){return e+t},ephta:function(e,t){return e>>>t},MPJtU:function(e,t){return e>>>t},hjAJQ:function(e,t){return e^t},PNekb:function(e,t){return e>>>t},xNcVw:function(e,t){return e+t},TSbUR:function(e,t){return e+t},Wvilv:function(e,t,i){return e(t,i)},NxXlF:function(e,t){return e&t},DnKUb:function(e,t){return e>>>t},KSICa:function(e,t,i){return e(t,i)},FFvSo:function(e,t){return e-t},pdPom:function(e,t){return e+t},CoBnB:function(e,t){return e>>>t}};switch(e){case 0:{let e=i[s(190)](t,0x8164d35d)>>>0,n=Math[s(226)](e^i[s(182)](e,15),0x37c82373),o=Math[s(226)](n^i[s(194)](n,13),0xa4955d1);return[e,255&i[s(216)](o,o>>>16)]}case 1:{let e=i[s(182)](Math[s(226)](t,0xc2569a5d)+0x299b133,0);return[e,255&i[s(229)](e^e>>>17,i[s(189)](e>>>28,8))]}case 2:{let e=i[s(204)](t,0x697d0bb7)>>>0,n=e^e<<7;return[e,Math[s(226)](n^i[s(194)](n,11),0xfb43a483)>>>19&255]}case 3:{let e=t+0xe5939839>>>0,n=i[s(190)](i[s(201)](a,e,11)^e,0x2965c351)>>>0;return[e,i[s(155)](Math[s(226)](n^n>>>12,0x228ce65)>>>21,255)]}case 4:{let e=i[s(154)](Math[s(226)](t,0xaadad1e9)+0xec5e86a1,0);return[e,255&i[s(191)](a,i[s(154)](e^i[s(194)](e,13),0),i[s(213)](32,i[s(194)](e,27)))]}default:{let e=i[s(183)](t,0xa645b893)>>>0,n=Math[s(226)](e,0x6a077c9d),o=Math[s(226)](n^i[s(171)](n,16),0xd6ea4269);return[e,i[s(190)](o^o>>>12,e>>>7)>>>0>>>8&255]}}},h=(e,t)=>{let i={UNiKI:function(e,t){return e===t},YFIcU:function(e,t){return e+t},VGEQQ:function(e,t){return e<t},WQVBu:function(e,t){return e-t},AtMHY:function(e,t){return e&t},HmTte:function(e,t){return e>>>t},gOdsW:function(e,t){return e<=t},ecIFu:function(e,t){return e|t},CoNeQ:function(e,t){return e|t},yQEMD:function(e,t){return e+t},BKuqp:function(e,t){return e+t},mpdkv:function(e,t){return e<<t},cuZSk:function(e,t){return e+t},jJDzp:function(e,t){return e%t},CRqfp:function(e,t){return e+t},uHDXK:function(e,t){return e<t},QAKOW:function(e,t,i){return e(t,i)},UVhnZ:function(e,t){return e^t}},n,o=((e,t)=>{let s=c;if(i[s(160)](0,e[s(163)])||e[s(163)]%4==1)return null;let n=[];for(let o=0;o<e[s(163)];o+=4){let r=e[s(173)](o,i[s(222)](o,4)),a=0;for(let e=0;i[s(187)](e,4);e++){let n=i[s(187)](e,r[s(163)])?t[s(198)](r[e]):0;if(n<0)return null;a=a<<6|n}for(let e=0;e<i[s(208)](r[s(163)],1);e++)n[s(219)](i[s(178)](i[s(217)](a,16-8*e),255))}return n})(e,t[s(172)]);if(!o||i[s(228)](o[s(163)],5))return null;let r=i[s(208)](o[s(163)],4),a=i[s(217)](i[s(210)](i[s(205)](o[r],o[i[s(167)](r,1)]<<8)|o[i[s(221)](r,2)]<<16,i[s(206)](o[i[s(168)](r,3)],24))^t[s(184)],0),h=t[s(227)][i[s(181)](Math[s(226)](a,0xe8980ba3)>>>16,6)],d=[],u=i[s(224)](a,t[s(184)])>>>0;for(let e=0;i[s(165)](e,r);e++){let[t,n]=i[s(157)](l,h,u);u=t,d[s(219)](i[s(159)](o[e],n))}let p=d[s(173)](0,-1);return p[s(203)](e=>e>=32&&e<=126)&&(n=t[s(184)],i[s(217)](p[s(169)]((e,t)=>Math[s(226)](e^t,0x7b18fb91),n),24)===d[d[s(163)]-1])?String[s(220)](...p):null},d=(e,t=r)=>{let i={CwDwP:function(e,t){return e==t},Lskef:s(214),YFMWm:function(e,t){return e!=t},aduNB:s(177)};if(!e||i[s(211)]!=typeof e)return e;let n=(e,n)=>{if(n&&i[s(197)](s(177),typeof n))return d(n,t);if((i[s(158)]===e||s(161)===e)&&s(186)==typeof n){var o;return i[s(230)](null,o=h(n,t))?o:n}return n};if(Array[s(215)](e))return e[s(162)]((e,t)=>n(String(t),e));let o={};return Object[s(180)](e)[s(225)](([e,t])=>{o[e]=n(e,t)}),o};function c(e,t){e-=154;let i=u(),s=i[e];void 0===c.ZnPLNG&&(c.GIWtJl=function(e){let t="",i="";for(let i=0,s,n,o=0;n=e.charAt(o++);~n&&(s=i%4?64*s+n:n,i++%4)&&(t+=String.fromCharCode(255&s>>(-2*i&6))))n="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+/=".indexOf(n);for(let e=0,s=t.length;e<s;e++)i+="%"+("00"+t.charCodeAt(e).toString(16)).slice(-2);return decodeURIComponent(i)},c.AAewcL={},c.ZnPLNG=!0);let n=e+i[0],o=c.AAewcL[n];return o?s=o:(s=c.GIWtJl(s),c.AAewcL[n]=s),s}function u(){let e=["tNHyBey","CgfYC2u","uuflt1C","thnRzwy","vvzOBLO","vu5Ps0K","zMfSBgjHy2S","BwfW","BgvUz3rO","rvrev1O","DuHeweS","CffPtMK","Evfftuq","y3vAu2S","CMvKDwnL","ntG2nfvTsuPfAG","q29cBKi","DgfIBgu","C2XPy2u","twXts2y","mZKWmtmWm1b3z2LNrW","mti2mtu3mMLVq1fjza","B2jQzwn0","qxrnsfK","t3vPwKW","zw50CMLLCW","AKPeENa","zxbODge","CgrqB20","A2v5","ntGXmJyYywzstfnV","C3rYAw5N","vKDfuve","nNPUzgTuqW","Ee5JvNC","qNjsD0K","s1njq2e","EYjPzci6msWIA2v5iJOXmJm3ndG5mde5lcj0ywjSzsi6iM1lnwTfD29htwv2BLrry3fmzfL6lwP0mZK0sJz4Ev8XmgHtsvbbuK9cvZHSq1vYwMLivKrWmMDoDwzZyLG3yuyIlcjVCMrLCIi6wZqSnsWXldaSmIWZxx0","mtfNB0PPqvG","tvbkDfu","ALfOv1m","ode3mM1AvNbhCW","q3DeD1a","Aw5KzxHpzG","nJeXmJbjr3jfzva","mLDoA2ntra","v3zPBhy","yM9UBu8","zxzLCNK","vfnIvvi","q29ozve","BxbKA3y","uMX3uxi","v1fwqNu","nJC0mJi4mezODwLQzq","zwnjrNu","ywr1tKi","mJH2svjtChu","rKz2u28","DxjS","AxnbCNjHEq","AgPbsLe","sg1uDgu","mtaWnJu0nw5XtMjeDq","ChvZAa","zNjVBunOyxjdB2rL","qKT1Cxa","wuzjy1u","zunvEfq","q1jXzNa","zM9YrwfJAa","Aw11Ba","B3jKzxi","z09KC1C","ue5LA2i","wuznv20","rg5lvwi"];return(u=function(){return e})()}
XH_DEC_Z = d;
XH_DEC_R = (e,t=r)=>{let i={jQhWS:function(e,t){return e==t},ETDWZ:function(e,t,i){return e(t,i)},MlSKf:function(e,t){return e!=t},pQiNi:s(177)},n=s(186)==typeof e?i[s(164)](h,e,t):null;if(!n)return null;try{let e=JSON[s(156)](n);if(!e||i[s(174)](i[s(166)],typeof e)||Array[s(215)](e))return null;let t={};return Object[s(180)](e)[s(225)](([e,n])=>{i[s(195)](s(186),typeof n)&&(t[e]=n)}),t}catch{return null}};
}


// ============================================================================
// xHamster 模块主逻辑 · 小果影视 模块 API 1
// ----------------------------------------------------------------------------
// 站点结构（2026-12 真实页面核对，zh.xhamster.com 中文界面）：
//   列表  /                         趋势（featured）
//         /{n}                      趋势翻页
//         /newest                   最新视频
//         /best/weekly              本周最佳
//         /categories/{slug}        分类，如 /categories/asian
//   搜索  /search/{关键词}?page={n}
//   详情  /videos/{slug}-{idShort}   idShort = xhXXXX（新）或纯数字（老）
//   SSR 数据全在 <script id="initials-script">window.initials={…}</script>
//        - 列表：layoutPage.videoListProps.videoThumbProps
//                分类：pagesCategoryComponent.trendingVideoListProps.videoThumbProps
//                搜索：searchResult.videoThumbProps
//        - 详情：videoEntity / videoModel / videoTagsComponent / xplayerSettings
//   播放源：xplayerSettings.sources 的 url 是加密串，xplayerRev 是 key；
//        用上面的 XH_DEC_Z / XH_DEC_R 解密后得到真实 HLS master。
// 模块函数一律同步，禁止 async。
// ============================================================================

const SITE = 'https://zh.xhamster.com';
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const HEADERS = {
  'User-Agent': UA,
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
  'Sec-Fetch-Dest': 'document',
  'Sec-Fetch-Mode': 'navigate',
  'Sec-Fetch-Site': 'none',
  'Upgrade-Insecure-Requests': '1',
};

// id 必须是不含 "/" 的 slug（App 会拒绝带斜杠的 id）。
// 分类名与路径来自站点 sidebar.items（79 个），剔除变性/同性/未成年风险类目。
const CATEGORIES = [
  { id: 'featured', name: '趋势', path: '/' },
  { id: 'newest', name: '最新', path: '/newest' },
  { id: 'best', name: '本周最佳', path: '/best/weekly' },
  { id: 'chinese', name: '中文', path: '/categories/chinese' },
  { id: 'asian', name: '亚洲', path: '/categories/asian' },
  { id: 'japanese', name: '日本', path: '/categories/japanese' },
  { id: 'american', name: '欧美', path: '/categories/american' },
  { id: 'milf', name: '人妻', path: '/categories/milf' },
  { id: 'mom', name: '人母', path: '/categories/mom' },
  { id: 'wife', name: '妻子', path: '/categories/wife' },
  { id: 'creampie', name: '内射', path: '/categories/creampie' },
  { id: 'cheating', name: '出轨', path: '/categories/cheating' },
  { id: 'blowjob', name: '口交', path: '/categories/blowjob' },
  { id: 'doggy', name: '后入式', path: '/categories/doggy-style' },
  { id: 'bigtits', name: '大奶', path: '/categories/big-tits' },
  { id: 'bigass', name: '大屁股', path: '/categories/big-ass' },
  { id: 'bigcock', name: '大鸡巴', path: '/categories/big-cock' },
  { id: 'bbc', name: '大黑屌', path: '/categories/bbc' },
  { id: 'naturaltits', name: '天然巨乳', path: '/categories/big-natural-tits' },
  { id: 'babe', name: '宝贝', path: '/categories/babe' },
  { id: 'homemade', name: '家庭自制', path: '/categories/homemade' },
  { id: 'amateur', name: '素人', path: '/categories/amateur' },
  { id: 'couple', name: '情侣', path: '/categories/couple' },
  { id: 'mature', name: '成熟', path: '/categories/mature' },
  { id: 'grandma', name: '奶奶', path: '/categories/granny' },
  { id: 'gilf', name: '老熟女', path: '/categories/gilf' },
  { id: 'anal', name: '肛交', path: '/categories/anal' },
  { id: 'threesome', name: '3P', path: '/categories/threesome' },
  { id: 'gangbang', name: '多对一群交', path: '/categories/gangbang' },
  { id: 'group', name: '群交', path: '/categories/group-sex' },
  { id: 'lesbian', name: '女同', path: '/categories/lesbian' },
  { id: 'female', name: '女性自慰', path: '/categories/female-masturbation' },
  { id: 'handjob', name: '手交', path: '/categories/handjob' },
  { id: 'footjob', name: '足交', path: '/categories/footjob' },
  { id: 'deepthroat', name: '深喉', path: '/categories/deep-throat' },
  { id: 'cumshot', name: '射精', path: '/categories/cumshot' },
  { id: 'ass', name: '屁股', path: '/categories/ass' },
  { id: 'bdsm', name: '捆绑SM', path: '/categories/bdsm' },
  { id: 'femdom', name: '女主调教', path: '/categories/femdom' },
  { id: 'hentai', name: '成人动漫', path: '/categories/hentai' },
  { id: 'cartoon', name: '卡通', path: '/categories/cartoon' },
  { id: 'massage', name: '按摩', path: '/categories/massage' },
  { id: 'closeup', name: '特写', path: '/categories/close-up' },
  { id: 'hairy', name: '毛发浓密', path: '/categories/hairy' },
  { id: 'vintage', name: '复古', path: '/categories/vintage' },
  { id: 'retro', name: '怀旧', path: '/categories/retro' },
  { id: 'compilation', name: '合集', path: '/categories/compilation' },
  { id: 'celebrity', name: '明星', path: '/categories/celebrity' },
  { id: 'bbw', name: '胖美女', path: '/categories/bbw' },
  { id: 'latina', name: '拉丁美女', path: '/categories/latina' },
  { id: 'hd', name: '高清视频', path: '/hd' },
  { id: 'fourk', name: '4K 色情', path: '/4k' },
];

function clean(value) {
  let text = String(value == null ? '' : value).replace(/<[^>]*>/g, ' ');
  if (text.indexOf('&') >= 0) {
    text = text
      .replace(/&#(\d+);/g, (all, code) => String.fromCharCode(Number(code)))
      .replace(/&#x([0-9a-f]+);/gi, (all, code) => String.fromCharCode(parseInt(code, 16)))
      .replace(/&quot;/g, '"')
      .replace(/&#39;|&apos;/g, "'")
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&');
  }
  return text.replace(/\s+/g, ' ').trim();
}

function get(path, referer) {
  const url = path.indexOf('http') === 0 ? path : SITE + path;
  let response;
  try {
    response = host.fetch({ url, headers: HEADERS, referer: referer || SITE + '/', anyStatus: true });
  } catch (error) {
    throw new Error('xHamster 连接失败：' + String((error && error.message) || error));
  }
  const status = response.status || 0;
  const body = response.body || '';
  if (status < 200 || status >= 300) {
    const error = new Error('xHamster 返回 HTTP ' + status + '（' + path + '）');
    error.status = status;
    throw error;
  }
  return body;
}

// 从 HTML 里取 window.initials JSON（站点全站 SSR 数据都在这里）
function initialsOf(html) {
  const source = String(html || '');
  const m = source.match(/<script id="initials-script"[^>]*>([\s\S]*?)<\/script>/i);
  if (!m) return null;
  let raw = m[1].trim().replace(/^window\.initials\s*=\s*/, '').replace(/;\s*$/, '');
  try { return JSON.parse(raw); } catch (e) { return null; }
}

// 从各页面 SSR 中拿到视频卡片数组（三种页面路径不同）
function cardsOf(initials) {
  if (!initials) return [];
  const lp = initials.layoutPage || {};
  let arr = lp.videoListProps && lp.videoListProps.videoThumbProps;
  // 分类页的 pagesCategoryComponent 在顶层（不在 layoutPage 里），两种都兼容
  const pcc = lp.pagesCategoryComponent || initials.pagesCategoryComponent;
  if (!arr) arr = pcc && pcc.trendingVideoListProps && pcc.trendingVideoListProps.videoThumbProps;
  // /hd、/4k 等筛选页卡片在 layoutPage.trendingVideoListProps 里（实测 50 条）
  if (!arr) arr = lp.trendingVideoListProps && lp.trendingVideoListProps.videoThumbProps;
  if (!arr) arr = initials.searchResult && initials.searchResult.videoThumbProps;
  return Array.isArray(arr) ? arr : [];
}

// 从详情 URL 提取短 ID：/videos/xxx-xhQdnJs => xhQdnJs；/videos/xxx-13835539 => 13835539
function idFromUrl(url) {
  const m = String(url || '').match(/\/videos\/[^/]*?-([A-Za-z0-9]+)\/?(?:\?|$)/);
  return m ? m[1] : '';
}

function formatDuration(seconds) {
  const s = Math.max(0, Math.floor(Number(seconds) || 0));
  if (!s) return '';
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  if (h > 0) return h + ':' + (m < 10 ? '0' + m : m) + ':' + (sec < 10 ? '0' + sec : sec);
  return m + ':' + (sec < 10 ? '0' + sec : sec);
}

function toDrama(card) {
  const id = idFromUrl(card.pageURL);
  const drama = {
    id: host.dramaId(id),
    source: host.source,
    sourceId: id,
    title: clean(card.title).slice(0, 160),
    name: clean(card.title).slice(0, 160),
    desc: '',
    intro: '',
    cover: card.thumbURL || card.imageURL || '',
    totalEpisode: 1,
  };
  if (card.duration) drama.durationText = formatDuration(card.duration);
  if (card.created) drama.onlineDate = new Date(Number(card.created) * 1000).toISOString().slice(0, 10);
  return drama;
}

// 站点翻页一律路径式 /{path}/{n}（实测 /newest/2、/best/weekly/2、/hd/2、
// /4k/2、/categories/milf/2、首页 /2；旧的 ?page=N 会被站点忽略，永远返回第 1 页）。
function listPath(category, page) {
  const entry = CATEGORIES.filter((item) => item.id === category)[0] || CATEGORIES[0];
  const index = Math.max(1, Number(page || 1) < 1 ? 1 : Math.floor(Number(page || 1)));
  if (index <= 1) return entry.path;
  return entry.path === '/' ? '/' + index : entry.path + '/' + index;
}

// 从 initials 取站点分页信息：列表/首页在 layoutPage，分类页在 pagesCategoryComponent。
function paginationOf(initials) {
  if (!initials) return null;
  const fromCategory =
    initials.pagesCategoryComponent && initials.pagesCategoryComponent.paginationProps;
  const fromLayout = initials.layoutPage && initials.layoutPage.paginationProps;
  return fromCategory || fromLayout || null;
}


module.exports = {
  validCategory(category) {
    return !category || CATEGORIES.some((e) => e.id === category);
  },

  categories() {
    return CATEGORIES;
  },

  catalogPage(page, category) {
    if (!this.validCategory(category)) throw new Error('没有分类 ' + category);
    const entry = CATEGORIES.filter((x) => x.id === category)[0] || CATEGORIES[0];
    const p = Math.max(1, Number(page || 1) < 1 ? 1 : Math.floor(Number(page || 1)));
    const path = p > 1 ? listPath(category, p) : entry.path;
    let html;
    try {
      html = get(path);
    } catch (e) {
      // 超过末页站点返回 404：翻页越界当作没有更多，不要抛给用户
      if (p > 1 && e && (e.status === 404 || e.status === 410)) {
        return { items: [], hasMore: false };
      }
      throw e;
    }
    const initials = initialsOf(html);
    const raw = cardsOf(initials);
    const items = raw.filter((v) => idFromUrl(v.pageURL)).map(toDrama);
    for (const it of items) {
      try { host.cacheSet('card:' + it.sourceId, JSON.stringify(it), 30 * 60 * 1000); } catch (e) {}
    }
    // 用站点真实末页号判 hasMore（旧 items.length>=20 每页 46 条永远 true，
    // 一过末页就无限 404/重复加载）。没有分页信息时退回按条数估算。
    const last = Number((paginationOf(initials) || {}).lastPageNumber) || 0;
    const hasMore = last > 0 ? p < last : items.length >= 20;
    return { items, hasMore };
  },

  search(page, query) {
    const kw = clean(query || '');
    if (!kw) return { items: [], hasMore: false };
    const p = Math.max(1, Number(page || 1) < 1 ? 1 : Math.floor(Number(page || 1)));
    const path = '/search/' + encodeURIComponent(kw.replace(/\s+/g, '+')) + '?page=' + p;
    let html = '';
    try { html = get(path); } catch (e) { return { items: [], hasMore: false }; }
    const initials = initialsOf(html);
    const raw = cardsOf(initials);
    const items = raw.filter((v) => idFromUrl(v.pageURL)).map(toDrama);
    for (const it of items) {
      try { host.cacheSet('card:' + it.sourceId, JSON.stringify(it), 30 * 60 * 1000); } catch (e) {}
    }
    // 搜索页分页信息在 initials.pagination（maxPages 为总页数）；无则按条数估算。
    const paging = initials && initials.pagination;
    const maxPages = paging ? Number(paging.maxPages) : 0;
    const hasMore = maxPages > 0 ? p < maxPages : items.length >= 20;
    return { items, hasMore };
  },

  detail(sourceId) {
    const id = String(sourceId || '').trim().match(/^[A-Za-z0-9]+$/);
    if (!id) throw new Error('xHamster 视频 ID 无效');
    const key = id[0];
    let cached = null;
    try { cached = JSON.parse(String(host.cacheGet('card:' + key) || 'null')); } catch (e) { cached = null; }

    const pageUrl = SITE + '/videos/x-' + key;
    const html = get(pageUrl);
    const j = initialsOf(html);
    if (!j) throw new Error('xHamster 详情数据为空（可能被拦截）');
    const v = j.videoEntity || {};
    const m = j.videoModel || {};
    const tc = j.videoTagsComponent || {};

    const title = clean(v.title || m.title) || (cached && cached.title) || key;
    const cover = v.thumbBig || m.thumbURL || (cached && cached.cover) || '';

    // 演员：pornstarModels（真演员）优先，其次 tags 里 isPornstar/isCeleb 的项
    const actors = [];
    const seenActor = {};
    (v.pornstarModels || []).forEach(function (p) {
      const name = clean((p.nameI18n && p.nameI18n['zh-cn'] && p.nameI18n['zh-cn'].value) || p.name || p.nameNormalized);
      if (name && !seenActor[name]) { seenActor[name] = 1; actors.push(name); }
    });
    (tc.tags || []).forEach(function (t) {
      if (!t.isPornstar && !t.isCeleb) return;
      const name = clean(t.name);
      if (name && !seenActor[name]) { seenActor[name] = 1; actors.push(name); }
    });

    // 作者：站点 model.author（uploader），拿不到就留空，不硬造
    let author = '', authorId = '';
    if (m.author && m.author.name) {
      author = clean(m.author.name);
      authorId = String(m.author.id || '');
    }

    // 标签：tags 里的 cat / tag 项（排除演员，避免重复）
    const tags = [];
    const seenTag = {};
    (tc.tags || []).forEach(function (t) {
      if (t.isPornstar || t.isCeleb || t.isUploader) return;
      const name = clean(t.name);
      if (name && !seenTag[name]) { seenTag[name] = 1; tags.push(name); }
    });

    // 发布日期：videoModel.created 是 Unix 秒
    let onlineDate = '';
    if (m.created) {
      try { onlineDate = new Date(Number(m.created) * 1000).toISOString().slice(0, 10); } catch (e) {}
    }

    // 缓存播放源，resolveMedia 时解密，避免详情页做重活
    try {
      if (j.xplayerSettings && j.xplayerSettings.sources && j.xplayerRev) {
        host.cacheSet('srcs:' + key, JSON.stringify({
          sources: j.xplayerSettings.sources,
          rev: j.xplayerRev,
          durationMs: Math.round((Number(v.duration || m.duration) || 0) * 1000),
        }), 10 * 60 * 1000);
      }
    } catch (e) {}

    const drama = {
      id: host.dramaId(key),
      source: host.source,
      sourceId: key,
      title: title,
      name: title,
      desc: clean(v.description || m.description || ''),
      intro: '',
      cover: cover,
      totalEpisode: 1,
    };
    if (v.duration || m.duration) drama.durationText = formatDuration(v.duration || m.duration);
    if (onlineDate) drama.onlineDate = onlineDate;
    if (actors.length) drama.actors = actors;
    if (author) { drama.author = author; if (authorId) drama.authorId = authorId; }
    if (tags.length) drama.tags = tags;
    if (v.maxResolution) drama.badge = v.maxResolution;

    try { host.cacheSet('card:' + key, JSON.stringify({ sourceId: key, title, cover, author, authorId }), 30 * 60 * 1000); } catch (e) {}

    return {
      drama: drama,
      chapters: [{
        id: host.chapterId(key, 'video'),
        source: host.source,
        title: '正片',
        currentEpisode: 1,
        videoUrl: 'xhamster-play://' + key,
        pageUrl: pageUrl,
        referer: pageUrl,
      }],
    };
  },

  // ---- 播放源解密 ----
  _sources(j) {
    xhInitDecoder();
    const key = XH_DEC_R(j.rev || j.xplayerRev);
    const sources = XH_DEC_Z(JSON.parse(JSON.stringify(j.sources || j.xplayerSettings && j.xplayerSettings.sources)));
    // host-swap：把解密后 URL 的 host 首段按 key 映射替换
    function swap(o, path) {
      if (Array.isArray(o)) { o.forEach(function (x, i) { swap(x, path.concat(String(i))); }); return; }
      if (!o || typeof o !== 'object') return;
      for (const k of Object.keys(o)) {
        const val = o[k];
        if ((k === 'url' || k === 'fallback') && typeof val === 'string') {
          let mapKey = '';
          if (path[0] === 'hls') mapKey = 'hls.' + path[1] + (k === 'fallback' ? '.fallback' : '');
          else if (path[0] === 'standard') {
            const q = (o.quality || path[2] || '');
            mapKey = 'standard.' + path[1] + '.' + q + '.' + (k === 'fallback' ? 'fallback' : 'prime');
          }
          const h = key && key[mapKey];
          if (h) {
            o[k] = val.replace(/^(https?:\/\/)([^\/]+)/, function (all, scheme, authority) {
              const parts = authority.split('.');
              if (parts.length < 2) return all;
              parts[0] = h;
              return scheme + parts.join('.');
            });
          }
        } else if (val && typeof val === 'object') swap(val, path.concat(k));
      }
    }
    swap(sources, []);
    return sources;
  },

  _masterUrl(sources) {
    if (!sources) return '';
    // 优先 h264 的 HLS master（av1 在 iOS 上不通用），fallback 兜底
    const hls = sources.hls || {};
    const pick = hls.h264 || hls.av1 || {};
    return pick.url || pick.fallback || '';
  },

  // 从解密后的 sources 挑出所有可用的 h264 单档（每档一条独立 m3u8）。
  // 站点 standard.h264 数组自带 144/240/480/720/1080/2160p 每档 URL，
  // 直接用单档可以避免播放器打开 master 后跑 ABR 探测：
  //   - 起播要等带宽探测，高码率档（4K）首帧慢；
  //   - 拖动进度会重新选档并预缓冲对应分片，卡顿明显。
  // 返回按画质从高到低排序的 [{ url, referer, quality }]。
  _tierList(sources, referer) {
    const std = (sources && sources.standard && sources.standard.h264) || [];
    const list = [];
    for (const entry of std) {
      const url = String((entry && entry.url) || '');
      const label = String((entry && (entry.quality || entry.label)) || '');
      if (!url || label === 'auto') continue;
      const m = label.match(/(\d+)\s*p/i);
      const height = m ? Number(m[1]) : 0;
      if (!height || url.indexOf('.m3u8') < 0) continue;
      list.push({ url: url, referer: referer || SITE + '/', quality: height });
    }
    list.sort((a, b) => b.quality - a.quality);
    // 同一画质去重
    const seen = {}, unique = [];
    for (const item of list) {
      if (seen[item.quality] || seen[item.url]) continue;
      seen[item.quality] = 1; seen[item.url] = 1;
      unique.push(item);
    }
    return unique;
  },

  resolveMedia(task) {
    let key = '';
    const fromDrama = String((task && task.dramaId) || '').split(':');
    if (fromDrama.length >= 2) key = fromDrama[1];
    if (!key) {
      const fromChapter = String((task && task.chapter && task.chapter.id) || '').split(':');
      if (fromChapter.length >= 3) key = fromChapter[1];
    }
    if (!key) throw new Error('无法确定 xHamster 视频 ID');
    const pageUrl = SITE + '/videos/x-' + key;

    let pack = null;
    try { pack = JSON.parse(String(host.cacheGet('srcs:' + key) || 'null')); } catch (e) {}
    if (!pack || !pack.sources || !pack.rev) {
      const html = get(pageUrl);
      const j = initialsOf(html);
      if (!j || !j.xplayerSettings || !j.xplayerSettings.sources || !j.xplayerRev) {
        throw new Error('xHamster 播放源为空（可能被拦截或视频已删除）');
      }
      pack = { sources: j.xplayerSettings.sources, rev: j.xplayerRev,
        durationMs: Math.round((Number(j.videoEntity && j.videoEntity.duration) || 0) * 1000) };
      try { host.cacheSet('srcs:' + key, JSON.stringify(pack), 10 * 60 * 1000); } catch (e) {}
    }

    const sources = this._sources(pack);
    const master = this._masterUrl(sources);
    if (!master) throw new Error('xHamster 解密后没有可用的 HLS 地址');

    // 优化：不再把 master 多码率列表直接交给播放器。master 会让 mpv 先跑
    // ABR 带宽探测才起播，高码率档（4K）首帧慢；拖动进度还会重新选档、预缓冲
    // 分片，表现为「有的视频慢、拖动缓冲慢」。改用站点自带的单档 m3u8：
    // 每档都是独立列表，打开即用，不探测；封顶 1080p（手机屏幕用不到 2160p，
    // 且高码率反而拖慢缓冲），其余档放进 variants 供画质菜单切换。
    const tiers = this._tierList(sources, pageUrl).filter((t) => t.quality <= 1080);
    if (tiers.length) {
      const primary = tiers[0];
      const media = host.prepareWebMedia({ url: primary.url, referer: pageUrl, quality: primary.quality }, 'xHamster');
      if (media && media.playlist) {
        media.durationMs = media.durationMs || pack.durationMs || 0;
        media.variants = tiers.slice(1);
        return media;
      }
    }
    // 单档取不到时退回 master，至少保证能播。
    const fallback = host.prepareWebMedia({ url: master, referer: pageUrl, quality: 1080 }, 'xHamster');
    if (fallback) fallback.durationMs = fallback.durationMs || pack.durationMs || 0;
    return fallback;
  },
};
