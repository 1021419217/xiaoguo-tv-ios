package core

import (
	"net/url"
	"strings"
	"sync"
	"time"
)

// 站点验证通过后，由 App 侧那台真正过了 Cloudflare 挑战的 WKWebView 把页面抓回来，
// 注入到这里。Go 的 tls-client 指纹再像 Safari 也和真 WebKit 对不上，Cloudflare 会
// 二次拦截；模块取页时命中这份缓存就直接用 HTML，不再走自己的 TLS 栈。
// 这正是 iDuanJu「URLSession 被拦就改用验证过的 WebView fetch」那一层在小果同步
// FFI 架构下的等价实现。
type webPageEntry struct {
	Body string
	At   time.Time
}

var webPageCache = struct {
	sync.RWMutex
	pages   map[string]webPageEntry
	pending map[string]time.Time // 被挑战、待 WebView 抓取的 URL
}{
	pages:   map[string]webPageEntry{},
	pending: map[string]time.Time{},
}

// 页面缓存只服务短时间内的一轮取页，避免旧 HTML 长期压住站点更新。
const webPageTTL = 10 * time.Minute

// webPageKey 统一归一化 URL：去掉 fragment，空 host 也给个稳定串。
func webPageKey(raw string) string {
	raw = strings.TrimSpace(raw)
	if u, err := url.Parse(raw); err == nil {
		u.Fragment = ""
		return u.String()
	}
	return raw
}

// SetWebPage 注入一页 WebView 抓回的 HTML。
func SetWebPage(pageURL, body string) {
	key := webPageKey(pageURL)
	if key == "" || body == "" {
		return
	}
	webPageCache.Lock()
	webPageCache.pages[key] = webPageEntry{Body: body, At: time.Now()}
	delete(webPageCache.pending, key)
	webPageCache.Unlock()
}

// WebPage 命中未过期的缓存页。
func WebPage(pageURL string) (string, bool) {
	key := webPageKey(pageURL)
	webPageCache.RLock()
	entry, found := webPageCache.pages[key]
	webPageCache.RUnlock()
	if !found || time.Since(entry.At) > webPageTTL {
		return "", false
	}
	return entry.Body, true
}

// NoteChallenged 记录一个被 Cloudflare 挑战的 URL，供 App 侧用验证过的 WebView 重抓。
func NoteChallenged(pageURL string) {
	key := webPageKey(pageURL)
	if key == "" {
		return
	}
	webPageCache.Lock()
	webPageCache.pending[key] = time.Now()
	webPageCache.Unlock()
}

// TakePendingWebPages 取出并清空待抓 URL（验证成功后调用一次）。
func TakePendingWebPages() []string {
	webPageCache.Lock()
	defer webPageCache.Unlock()
	var out []string
	for key := range webPageCache.pending {
		if time.Since(webPageCache.pending[key]) <= webPageTTL {
			out = append(out, key)
		}
		delete(webPageCache.pending, key)
	}
	return out
}

// PeekPendingWebPages 只读地看待抓 URL，不清空队列。
// 供播放页自动重抓使用：它比人工验证更早触发，不能把验证要用的队列抢走。
func PeekPendingWebPages() []string {
	webPageCache.RLock()
	defer webPageCache.RUnlock()
	var out []string
	for key, at := range webPageCache.pending {
		if time.Since(at) <= webPageTTL {
			out = append(out, key)
		}
	}
	return out
}

// ClearWebPages 清空缓存与待抓队列（验证信息变化、切换用户时调用）。
func ClearWebPages() {
	webPageCache.Lock()
	webPageCache.pages = map[string]webPageEntry{}
	webPageCache.pending = map[string]time.Time{}
	webPageCache.Unlock()
}

// hostOfURL 取 URL 主机名，用和验证凭据相同的归一化规则（去 www.、去端口），
// 保证主机键一致。解析失败返回空串。
func hostOfURL(raw string) string {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil {
		return ""
	}
	return challengeHostKey(u.Hostname())
}

// looksLikeJSChallengeShell 识别 Cloudflare 的 JS 挑战空壳页：前 8000 字节
// 密集出现 _0xXXXX( 形式的混淆函数，且完全没有常见内容标签。正常页面（即便是
// SPA 或尾部带 CF 注入脚本）几乎总有 <div>/<title>/<video>/<li> 之一，不会命中。
// 用 strings 手写计数避免引入正则依赖；阈值 8 远低于实测壳页的 110，留足余量。
func looksLikeJSChallengeShell(lowerHead string) bool {
	for _, tag := range []string{"<title", "<h1", "<h2", "og:title", "twitter:title", "<article", "<video", "<div", "<li", "<p>"} {
		if strings.Contains(lowerHead, tag) {
			return false
		}
	}
	count := 0
	for i := 0; i+6 <= len(lowerHead); {
		if lowerHead[i] == '_' && lowerHead[i+1] == '0' && lowerHead[i+2] == 'x' {
			j := i + 3
			hex := 0
			for j < len(lowerHead) && hex < 8 {
				c := lowerHead[j]
				if (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') {
					hex++
					j++
					continue
				}
				break
			}
			if hex >= 4 && j < len(lowerHead) && lowerHead[j] == '(' {
				count++
				if count >= 8 {
					return true
				}
				i = j + 1
				continue
			}
		}
		i++
	}
	return false
}

// looksLikeChallengeBody 判断一段 HTML 是不是 Cloudflare 挑战页。用于决定
// 要不要把 URL 加入待抓队列（触发 WebView 验证），以及缓存命中时该不该弃用。
//
// 判据必须只认「挑战页强特征」，绝不能把 challenge-platform 单独当判据：
// Cloudflare 会在**正常通过的页面**尾部自动注入
// /cdn-cgi/challenge-platform/scripts/jsd/main.js，几乎所有过了 CF 的站都有。
// 之前把 challenge-platform 列进来，导致 xgroovy(XGroovy) 等站每次抓分类页
// 都被误判成「要验证」→ 弹验证 → WebView 抓回的正常页仍带这段脚本 → 再判
// 挑战 → 反复验证死循环，只有验证时缓存命中的一两个分类能显示。
// 与 network_limiter.go 的 catalogLooksChallenged 保持同一口径。
func looksLikeChallengeBody(body string) bool {
	head := body
	if len(head) > 8000 {
		head = head[:8000]
	}
	lower := strings.ToLower(head)

	// Cloudflare 的 JS challenge 空壳页（missav 等站偶发返回）：整页是压缩混淆
	// JS，没有任何可解析内容标签，也没有「just a moment / cf_chl_opt」这类文字
	// 特征，CF 脚本注入在页尾（>70000 字节）远超本函数扫描的前 8000 字，所以老
	// 判据全部落空 → 空壳被当正常页喂给模块 → 模块取不到 h1/og:title 抛「详情
	// 缺少视频标题」。这里用结构特征识别：前 8000 字密集出现 _0xXXXX( 混淆函数
	// 定义（本例 110 个）且完全没有内容标签。判据只在「无任何内容标签」时生效，
	// 正常页一定有 <div>/<title>/<video> 等，绝不会被误伤。
	if looksLikeJSChallengeShell(lower) {
		return true
	}

	if strings.Contains(lower, "just a moment") ||
		strings.Contains(lower, "cf-chl-opt") ||
		strings.Contains(lower, "cf_chl_opt") ||
		strings.Contains(lower, "attention required") ||
		strings.Contains(lower, "challenge-form") ||
		strings.Contains(lower, "challenge-running") ||
		strings.Contains(lower, "challenge-stage") ||
		strings.Contains(lower, "checking your browser") ||
		strings.Contains(lower, "verifying you are human") {
		return true
	}
	// 「请稍候/請稍候」正常页面的加载提示里也可能出现，必须同时带 cf- 标记才算挑战。
	return (strings.Contains(lower, "请稍候") || strings.Contains(lower, "請稍候")) &&
		strings.Contains(lower, "cf-")
}
