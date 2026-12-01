package core

import (
	"encoding/json"
	"strings"
	"sync"
)

// 站点人机验证（Cloudflare 的 cf_clearance 之类）拿到的东西。
//
// 纯 HTTP 客户端过不了带 JS 的挑战，只能由 App 侧用一个真正的 WebView 走一遍
// 验证，再把 cookie 和 WebView 的真实 User-Agent 回填到这里。Cloudflare 把
// cf_clearance 绑在「解挑战时用的 UA」上，所以后续所有请求必须原样带上这串
// UA，模块用 host.challengeUA(主机名) / host.challengeCookie(主机名) 取即可。
type challengeCookieStore struct {
	mu     sync.RWMutex
	values map[string]challengeCredential
}

type challengeCredential struct {
	Cookie    string `json:"cookie"`
	UserAgent string `json:"ua"`
}

var challengeCookies = &challengeCookieStore{values: map[string]challengeCredential{}}

func challengeHostKey(host string) string {
	key := strings.ToLower(strings.TrimSpace(host))
	key = strings.TrimPrefix(key, "www.")
	if index := strings.IndexByte(key, ':'); index >= 0 {
		key = key[:index]
	}
	return key
}

// 验证凭据（cf_clearance + WebView 真实 UA）是否对该主机生效，由站源模块自己
// 在 manifest 里用 challengeCredential 声明。这样新增一个需要验证的站点只需改
// 模块、不用改 App 也不用发版；模块声明始终优先。
//
// 只有还没声明该字段的老模块才走下面的兼容名单——它只读、不再增长，纯粹为了
// 让用户更新 App 后、还没来得及更新模块时行为不退化。所有模块都升级后即可删除。
//
// 背景：Cloudflare 把 cf_clearance 绑在解挑战时的 UA + TLS 指纹上，验证后必须用
// WebView 的 Safari 指纹 + 真 UA 重发，否则会被判成「换浏览器的机器人」而作废。
// 反过来，验证过期的站点继续用旧凭据会被拖进反复验证死循环（MissAV 当年的
// 问题），所以模块可以显式声明 false 强制走干净 Chrome 指纹。
var legacyChallengeHosts = []string{
	"jable.tv", "fs1.app", "mushroomtrack.com",
	"avple.tv", "avple.app", "cdnedge.live",
	"5lxtv.com", "avtube.xyz",
	"spankbang.com", "spankbang.party",
	"91porn.com",
}

func isVerifiedChallengeHost(host string) bool {
	key := challengeHostKey(host)
	if key == "" {
		return false
	}
	// 模块声明优先：先按 host 找到所属站源，读它的 challengeCredential。
	if source, ok := registeredSource(key); ok {
		if descriptor, found := registeredDescriptor(source); found && descriptor.ChallengeCredential != nil {
			return *descriptor.ChallengeCredential
		}
	}
	for _, root := range legacyChallengeHosts {
		if key == root || strings.HasSuffix(key, "."+root) {
			return true
		}
	}
	return false
}

func challengeLookup(host string) challengeCredential {
	key := challengeHostKey(host)
	if key == "" || !isVerifiedChallengeHost(host) {
		return challengeCredential{}
	}
	challengeCookies.mu.RLock()
	defer challengeCookies.mu.RUnlock()
	if value, found := challengeCookies.values[key]; found {
		return value
	}
	// 父域兜底：m.jable.tv → jable.tv
	for name, value := range challengeCookies.values {
		if strings.HasSuffix(key, "."+name) {
			return value
		}
	}
	return challengeCredential{}
}

// ChallengeCookie 返回该主机可用的验证 cookie，没有则返回空串。
func ChallengeCookie(host string) string { return challengeLookup(host).Cookie }

// ChallengeUserAgent 返回解挑战时用的真实 UA，没有则返回空串。
func ChallengeUserAgent(host string) string { return challengeLookup(host).UserAgent }

func SetChallenge(host, cookie, userAgent string) string {
	key := challengeHostKey(host)
	if key == "" {
		return ""
	}
	challengeCookies.mu.Lock()
	defer challengeCookies.mu.Unlock()
	previous := challengeCookies.values[key]
	if strings.TrimSpace(cookie) == "" && strings.TrimSpace(userAgent) == "" {
		delete(challengeCookies.values, key)
		return ""
	}
	if strings.TrimSpace(cookie) != "" {
		previous.Cookie = strings.TrimSpace(cookie)
	}
	if strings.TrimSpace(userAgent) != "" {
		previous.UserAgent = strings.TrimSpace(userAgent)
	}
	challengeCookies.values[key] = previous
	return key
}

func loadChallengeCookies(data []byte) {
	if len(data) == 0 {
		return
	}
	var values map[string]challengeCredential
	if json.Unmarshal(data, &values) != nil {
		return
	}
	challengeCookies.mu.Lock()
	defer challengeCookies.mu.Unlock()
	for host, value := range values {
		if key := challengeHostKey(host); key != "" {
			challengeCookies.values[key] = value
		}
	}
}

func dumpChallengeCookies() []byte {
	challengeCookies.mu.RLock()
	defer challengeCookies.mu.RUnlock()
	if len(challengeCookies.values) == 0 {
		return nil
	}
	data, err := json.Marshal(challengeCookies.values)
	if err != nil {
		return nil
	}
	return data
}

const challengeCookieState = "challenge-cookies"
