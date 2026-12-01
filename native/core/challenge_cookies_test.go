package core

import "testing"

func boolPtr(value bool) *bool { return &value }

// 核心行为：凭据默认生效，不需要任何登记。
// 旧白名单是「默认不生效、必须登记」，漏登记就静默失效（91porn 就是这么坏的）。
func TestChallengeCredentialDefaultsToEnabled(t *testing.T) {
	SetChallenge("default-on.test", "cf_clearance=abc", "UA-X")
	defer SetChallenge("default-on.test", "", "")

	if got := ChallengeCookie("default-on.test"); got != "cf_clearance=abc" {
		t.Fatalf("未声明站点的凭据应默认生效，实际 %q", got)
	}
	if got := ChallengeUserAgent("default-on.test"); got != "UA-X" {
		t.Fatalf("未声明站点的 UA 应默认生效，实际 %q", got)
	}
}

// 个别站点（如 MissAV）带旧凭据会被判成换浏览器的机器人、陷入反复验证，
// 由模块显式声明 false 排除。这个声明写在模块里，不用改 App。
func TestChallengeCredentialExplicitFalseOptsOut(t *testing.T) {
	const source = "cdecl-off-test"
	Register(SourceDescriptor{
		ID: source, Aliases: []string{"declared-off.test"},
		ChallengeCredential: boolPtr(false),
	}, func(*Downloader) Provider { return nil })
	defer Unregister(source)

	SetChallenge("declared-off.test", "c=1", "ua")
	defer SetChallenge("declared-off.test", "", "")

	if got := ChallengeCookie("declared-off.test"); got != "" {
		t.Fatalf("显式 false 应排除凭据，实际返回 %q", got)
	}
	if got := ChallengeUserAgent("declared-off.test"); got != "" {
		t.Fatalf("显式 false 应排除 UA，实际返回 %q", got)
	}
}

func TestChallengeCredentialExplicitTrueKeepsEnabled(t *testing.T) {
	const source = "cdecl-on-test"
	Register(SourceDescriptor{
		ID: source, Aliases: []string{"declared-on.test"},
		ChallengeCredential: boolPtr(true),
	}, func(*Downloader) Provider { return nil })
	defer Unregister(source)

	SetChallenge("declared-on.test", "c=1", "ua")
	defer SetChallenge("declared-on.test", "", "")

	if got := ChallengeCookie("declared-on.test"); got != "c=1" {
		t.Fatalf("显式 true 应生效，实际 %q", got)
	}
}

// www. 前缀要归一化，子域要靠父域兜底，否则模块用 m.xxx / 裸域查会查不到。
func TestChallengeHostKeyNormalizesAndFallsBack(t *testing.T) {
	SetChallenge("www.91porn.com", "cf_clearance=x", "UA")
	defer SetChallenge("91porn.com", "", "")

	if got := ChallengeCookie("91porn.com"); got != "cf_clearance=x" {
		t.Fatalf("www 前缀未归一化，ChallengeCookie = %q", got)
	}
	if got := ChallengeCookie("m.91porn.com"); got != "cf_clearance=x" {
		t.Fatalf("子域父域兜底失效，ChallengeCookie = %q", got)
	}
}

func TestSetChallengeClearsOnEmpty(t *testing.T) {
	SetChallenge("clear-cred.test", "c=1", "ua")
	if got := ChallengeCookie("clear-cred.test"); got == "" {
		t.Fatal("写入凭据失败")
	}
	SetChallenge("clear-cred.test", "", "")
	if got := ChallengeCookie("clear-cred.test"); got != "" {
		t.Fatalf("清空后仍返回 %q", got)
	}
}

func TestChallengeCookieUnknownHostEmpty(t *testing.T) {
	if got := ChallengeCookie("never-seen-cred.test"); got != "" {
		t.Fatalf("未存凭据的主机应返回空串，实际 %q", got)
	}
}
