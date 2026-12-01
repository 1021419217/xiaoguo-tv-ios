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
//
// 这里不再要求任何站点登记：谁过验证、存了凭据，凭据默认就对谁生效。
// 旧的 verifiedChallengeHosts 是「默认不生效、必须登记才生效」的白名单，代价是
// 每加一个需要验证的站点都得改 App、发新包，而且漏登记就静默失效（91porn 就是
// 这么被漏掉的，日志里那句「未登记为需要人机验证的站源」正是它）。
// 现在把默认值反过来：默认生效，个别「带旧凭据反而会被判成机器人」的站点
// 在模块 manifest 里写 "challengeCredential": false 显式排除。排除是极少数情况，
// 而且写在模块里，改模块即可，同样不需要改 App。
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

// 凭据默认对所有站点生效，不需要任何登记——这是和旧白名单最大的区别：
// 新增一个需要验证的站点，模块什么都不用声明就能用上凭据，不用改 App 发版。
//
// 只有一类站点需要显式排除：模块在 manifest 里写 "challengeCredential": false。
// 这类站点的特点是「过了验证反而更糟」——旧 cookie 绑定的 Safari 指纹和
// Go 客户端的 TLS 指纹对不上，带上去会被判成「换了浏览器的机器人」，陷入
// 反复验证的死循环（MissAV 历史上的问题）。排除声明写在模块里，改模块即可，
// 同样不用改 App。
func challengeCredentialEnabled(host string) bool {
	key := challengeHostKey(host)
	if key == "" {
		return false
	}
	if source, ok := registeredSource(key); ok {
		if descriptor, found := registeredDescriptor(source); found && descriptor.ChallengeCredential != nil {
			return *descriptor.ChallengeCredential
		}
	}
	return true
}

func challengeLookup(host string) challengeCredential {
	key := challengeHostKey(host)
	if key == "" || !challengeCredentialEnabled(host) {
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
