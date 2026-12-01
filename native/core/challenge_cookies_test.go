package core

import "testing"

// 验证站源白名单必须覆盖 91porn：它的详情页是真 Cloudflare 挑战，凭据若被
// challengeLookup 丢掉，用户就会陷入「提示已保存、却一直反复验证」的死循环。
func TestVerifiedChallengeHostsCovers91Porn(t *testing.T) {
	for _, host := range []string{
		"91porn.com", "www.91porn.com", "m.91porn.com", "WWW.91PORN.COM",
	} {
		if !isVerifiedChallengeHost(host) {
			t.Errorf("isVerifiedChallengeHost(%q) = false, want true", host)
		}
	}
	// 已登记的其他站不能因为这次改动被摘掉。
	for _, host := range []string{
		"jable.tv", "www.jable.tv", "spankbang.com", "avple.tv", "5lxtv.com",
	} {
		if !isVerifiedChallengeHost(host) {
			t.Errorf("isVerifiedChallengeHost(%q) = false, want true", host)
		}
	}
	// 明确不该参与验证态切换的站点（MissAV 历史上就是被它拖进死循环的）。
	for _, host := range []string{"missav.ws", "missav.com", "example.com", ""} {
		if isVerifiedChallengeHost(host) {
			t.Errorf("isVerifiedChallengeHost(%q) = true, want false", host)
		}
	}
}

func TestChallengeLookupReturns91PornCredential(t *testing.T) {
	// 用独立 key 避免污染真实凭据；测完清掉。
	const host = "www.91porn.com"
	defer func() {
		challengeCookies.mu.Lock()
		delete(challengeCookies.values, "91porn.com")
		challengeCookies.mu.Unlock()
	}()
	SetChallenge(host, "cf_clearance=test; x=1", "Test Safari UA")
	got := challengeLookup(host)
	if got.Cookie != "cf_clearance=test; x=1" {
		t.Errorf("cookie = %q, want saved credential", got.Cookie)
	}
	if got.UserAgent != "Test Safari UA" {
		t.Errorf("ua = %q, want saved UA", got.UserAgent)
	}
}
