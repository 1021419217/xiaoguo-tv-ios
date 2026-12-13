package core

import (
	"strconv"
	"strings"
	"testing"
)

// 回归：xgroovy(XGroovy) 正常分类页尾部带 Cloudflare 自动注入的
// /cdn-cgi/challenge-platform/scripts/jsd/main.js，绝不能被误判成挑战页。
// 误判会导致「弹验证 → WebView 抓回的正常页仍带这段脚本 → 再判挑战」的死循环，
// 表现为同一站反复要验证、只有验证时缓存命中的一两个分类能显示。
func TestLooksLikeChallengeIgnoresInjectedChallengePlatformScript(t *testing.T) {
	normal := `
<html><head><title>XGroovy</title></head><body>
<div class="item"><a href="/videos/123/abc/">video</a></div>
<div class="item"><a href="/videos/124/def/">video2</a></div>
<script>
var u='/cdn-cgi/challenge-platform/scripts/jsd/main.js?ray=a690572a3bd7095d',
a=document.createElement('scr'+'ipt');a.src=u;document.head.appendChild(a);
</script>
</body></html>`
	if looksLikeChallengeBody(normal) {
		t.Fatal("正常页（仅含 challenge-platform 注入脚本）不应被判为挑战页")
	}
}

// 回归：missav 偶发返回的 Cloudflare JS challenge 空壳页——整页压缩混淆 JS，
// 无 title/h1/div，也没有 just a moment 等文字特征（CF 脚本在页尾 >70000 字节）。
// 老判据全部落空 → 空壳被当正常页喂给模块 → 取不到标题抛「详情缺少视频标题」。
// 必须按结构特征识别成挑战页，触发 WebView 重抓真页面。
func TestLooksLikeChallengeDetectsJSChallengeShell(t *testing.T) {
	var b strings.Builder
	b.WriteString("<html><head><script>")
	// 110 个 _0xXXXX( 混淆函数定义，模拟实测壳页前 8000 字节。
	for i := 0; i < 110; i++ {
		b.WriteString("function _0x4a2f(){return _0xb251(")
		b.WriteString(strconv.Itoa(i))
		b.WriteString(")}")
	}
	b.WriteString("</script></head><body></body></html>")
	if !looksLikeChallengeBody(b.String()) {
		t.Fatal("JS 混淆空壳页应被判为挑战页，触发 WebView 重抓")
	}
}

// 正常页即使含少量混淆函数，只要有内容标签就不能判挑战（避免误伤 SPA / 正常页）。
func TestLooksLikeChallengeIgnoresNormalPageWithSomeObfuscation(t *testing.T) {
	normal := `<html><head><title>Video</title></head><body>
<div class="item"><a href="/v/123">watch</a></div>
<script>function _0x1a2b(){return 1}function _0x3c4d(){return 2}</script>
</body></html>`
	if looksLikeChallengeBody(normal) {
		t.Fatal("含内容标签的正常页（少量混淆函数）不应被判为挑战页")
	}
}

// 真正的 Cloudflare 挑战页必须仍被识别，避免放宽判据后漏掉真实验证。
func TestLooksLikeChallengeDetectsRealChallengePage(t *testing.T) {
	real := []string{
		`<html><title>Just a moment...</title><div id="cf-chl-opt">verify</div></html>`,
		`<html><form id="challenge-form">challenge-running</form></html>`,
		`<html>Checking your browser before accessing</html>`,
		`<html>please enable cookies — cf_chl_opt present</html>`,
		`<html>请稍候，正在验证 cf-browser-verification</html>`,
	}
	for i, body := range real {
		if !looksLikeChallengeBody(body) {
			t.Fatalf("真实挑战页样本[%d] 应被判为挑战页: %s", i, body)
		}
	}
}

// 「请稍候」单独出现不能算挑战（正常加载提示常见），必须带 cf- 标记。
func TestLooksLikeChallengeRequiresCfMarkForChineseWaitText(t *testing.T) {
	if looksLikeChallengeBody(`<html><div>请稍候，加载中</div></html>`) {
		t.Fatal("仅含「请稍候」的正常加载页不应被判为挑战页")
	}
	if !looksLikeChallengeBody(`<html><div>请稍候 cf-chl-opt 验证中</div></html>`) {
		t.Fatal("「请稍候」+cf- 标记应被判为挑战页")
	}
}

// 确认截断逻辑：强特征即便出现在 8000 字节之后也不影响（挑战特征都在页头），
// 而注入脚本出现在页尾不应阻断判定。这里只确保函数不 panic、行为稳定。
func TestLooksLikeChallengeOnLargeNormalPage(t *testing.T) {
	body := strings.Repeat("<div>filler</div>", 2000) +
		`<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js"></script>`
	if looksLikeChallengeBody(body) {
		t.Fatal("大体积正常页（页尾注入脚本）不应被判为挑战页")
	}
}
