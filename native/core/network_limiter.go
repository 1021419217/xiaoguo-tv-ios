package core

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

type requestGate struct {
	busy      bool
	lastStart time.Time
}

type RequestBackoff struct {
	host   string
	until  time.Time
	status int
	reason string
}

func (backoff *RequestBackoff) Error() string {
	reason := ""
	if backoff.reason != "" {
		reason = "：" + backoff.reason
	}
	seconds := max(1, int(time.Until(backoff.until).Seconds()+0.999))
	return fmt.Sprintf("%s HTTP %d%s，请在 %d 秒后重试", backoff.host, backoff.status, reason, seconds)
}

func catalogResponseBlockReason(response *http.Response, body []byte) string {
	if len(body) > 64*1024 {
		body = body[:64*1024]
	}
	page := strings.ToLower(string(body))
	reason := ""
	// 429 优先判为「限流」：Cloudflare 在限流时返回 HTTP 429 + 挑战页
	// （Cf-Mitigated: challenge、标题 Just a moment...）。旧逻辑会把它统一说成
	// 「站点要求浏览器验证」，把真正原因（请求太频繁）盖掉，用户以为是站点
	// 无故刁难。文案里保留「浏览器验证」字样，是为了 UI 的 needsBrowserVerify
	// 仍能识别、照旧给出验证入口（429 时完成验证通常也能放行）。
	if response.StatusCode == http.StatusTooManyRequests {
		reason = "请求过于频繁（被站点限流），可完成浏览器验证"
	} else if strings.Contains(page, "cloudflare") && (strings.Contains(page, "sorry, you have been blocked") || strings.Contains(page, "you are unable to access")) {
		reason = "Cloudflare 拒绝了当前请求"
	} else if catalogLooksChallenged(response, page) {
		reason = "站点要求浏览器验证，当前请求无法通过"
	}
	return reason
}

// catalogLooksChallenged 判断一份响应是否为 Cloudflare 人机验证页（用于报错/限流判定）。
//
// 注意：这里**不能**照搬 web_page_cache.go 的 looksLikeChallengeBody。那个函数是
// 「要不要把 URL 加入待抓队列」的宽松预判（注释写了「尺度宁可宽一点」），宽松无害；
// 但本函数决定的是「直接给用户报错」，宽松就会把正常页误报成验证页。
// 具体差异：challenge-platform 在正常页面尾部也会出现（Cloudflare 自动注入的
// /cdn-cgi/challenge-platform/scripts/jsd/main.js），绝不能单独当判据 —— 这是
// 之前放宽后最大的误伤隐患。这里只认「挑战页强特征」。
func catalogLooksChallenged(response *http.Response, lowerBody string) bool {
	if strings.EqualFold(response.Header.Get("Cf-Mitigated"), "challenge") {
		return true
	}
	if len(lowerBody) > 8000 {
		lowerBody = lowerBody[:8000]
	}
	for _, mark := range []string{
		"just a moment", "cf-chl-opt", "cf_chl_opt", "attention required",
		"challenge-form", "challenge-running", "challenge-stage",
		"checking your browser", "verifying you are human",
	} {
		if strings.Contains(lowerBody, mark) {
			return true
		}
	}
	// 「请稍候/請稍候」正常页面的加载提示里也可能出现，必须同时带 cf- 标记才算挑战。
	if (strings.Contains(lowerBody, "请稍候") || strings.Contains(lowerBody, "請稍候")) && strings.Contains(lowerBody, "cf-") {
		return true
	}
	return false
}

func (d *Downloader) catalogResponseError(request *http.Request, response *http.Response, body []byte) error {
	reason := catalogResponseBlockReason(response, body)
	if d.limiter != nil && reason != "" && response.StatusCode >= 200 && response.StatusCode < 300 {
		d.limiter.observeBlock(request, response)
	}

	host := strings.ToLower(request.URL.Hostname())
	if d.limiter != nil && (response.StatusCode == http.StatusForbidden || response.StatusCode == http.StatusTooManyRequests || reason != "") {
		d.limiter.mu.Lock()
		backoffs := d.limiter.backoffs
		if background, _ := request.Context().Value(BackgroundCatalogKey{}).(bool); background && response.StatusCode != http.StatusTooManyRequests {
			backoffs = d.limiter.backgroundBackoffs
		}
		if previous := backoffs[host]; previous != nil && previous.status == response.StatusCode {
			updated := *previous
			if reason != "" {
				updated.reason = reason
			}
			backoffs[host] = &updated
			d.limiter.mu.Unlock()
			return &updated
		}
		d.limiter.mu.Unlock()
	}
	if reason != "" {
		return fmt.Errorf("%s HTTP %d：%s", host, response.StatusCode, reason)
	}
	return fmt.Errorf("%s HTTP %d", host, response.StatusCode)
}

type requestLimiter struct {
	concurrency        int
	active             int
	foregroundWaiting  int
	lastForeground     time.Time
	interval           time.Duration
	mu                 sync.Mutex
	gates              map[string]*requestGate
	backoffs           map[string]*RequestBackoff
	backgroundBackoffs map[string]*RequestBackoff
	forbiddenStreaks   map[string]int
	blockedUrls        map[string]string
	changed            chan struct{}
}

const forbiddenStreakLimit = 3

type BackgroundCatalogKey struct{}

type requestLaneKey struct{}

func newRequestLimiter(concurrency int, interval time.Duration) *requestLimiter {
	if concurrency < 1 {
		concurrency = 1
	}
	return &requestLimiter{concurrency: concurrency, interval: interval, gates: map[string]*requestGate{}, backoffs: map[string]*RequestBackoff{}, backgroundBackoffs: map[string]*RequestBackoff{}, forbiddenStreaks: map[string]int{}, blockedUrls: map[string]string{}, changed: make(chan struct{})}
}

func (limiter *requestLimiter) notifyLocked() {
	close(limiter.changed)
	limiter.changed = make(chan struct{})
}

// clearBackoffs 在站点验证成功后清掉 403/429 冷却。否则 WebView 已经拿到
// 通行 cookie，Go 侧仍会按旧的 Retry-After 继续拒绝，表现就是「验证完还是
// 52 秒后重试、怎么点都没内容」。
func (limiter *requestLimiter) clearBackoffs() {
	limiter.mu.Lock()
	defer limiter.mu.Unlock()
	limiter.backoffs = map[string]*RequestBackoff{}
	limiter.backgroundBackoffs = map[string]*RequestBackoff{}
	limiter.forbiddenStreaks = map[string]int{}
	limiter.notifyLocked()
}

// lastBlockedURL 返回该主机最近一次被 403/429 拦下的真实 URL。
// 验证完成后用它补抓当前页，避免待抓队列为空时验证完仍然没内容。
func (limiter *requestLimiter) lastBlockedURL(host string) string {
	limiter.mu.Lock()
	defer limiter.mu.Unlock()
	return limiter.blockedUrls[strings.ToLower(strings.TrimSpace(host))]
}

func (limiter *requestLimiter) acquire(ctx context.Context, request *http.Request) (func(), error) {
	background, _ := ctx.Value(BackgroundCatalogKey{}).(bool)
	host := strings.ToLower(request.URL.Hostname())
	source := ProviderSourceForURL(request.URL.String())
	if source == "" {
		source = host
		if strings.HasSuffix(host, ".cloudfront.net") {
			source = "cloudfront"
		}
	}
	if lane, _ := ctx.Value(requestLaneKey{}).(string); lane != "" {
		source += "#" + lane
	}
	limiter.mu.Lock()
	if !background {
		limiter.foregroundWaiting++
		defer func() {
			limiter.mu.Lock()
			limiter.foregroundWaiting--
			limiter.notifyLocked()
			limiter.mu.Unlock()
		}()
	}
	gate := limiter.gates[source]
	if gate == nil {
		gate = &requestGate{}
		limiter.gates[source] = gate
	}
	limiter.mu.Unlock()
	for {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		limiter.mu.Lock()
		if backoff := limiter.backoffs[host]; backoff != nil && time.Now().Before(backoff.until) {
			limiter.mu.Unlock()
			return nil, backoff
		}
		if backoff := limiter.backgroundBackoffs[host]; background && backoff != nil && time.Now().Before(backoff.until) {
			limiter.mu.Unlock()
			return nil, backoff
		}
		delay := time.Until(gate.lastStart.Add(limiter.interval))
		if background {

			if idleDelay := time.Until(limiter.lastForeground.Add(limiter.interval)); idleDelay > delay {
				delay = idleDelay
			}
		}
		lowPriorityReady := !background || limiter.foregroundWaiting == 0 && limiter.active == 0
		if lowPriorityReady && !gate.busy && limiter.active < limiter.concurrency && delay <= 0 {
			gate.busy = true
			gate.lastStart = time.Now()
			limiter.active++
			limiter.mu.Unlock()
			break
		}
		changed := limiter.changed
		limiter.mu.Unlock()
		var timer *time.Timer
		var deadline <-chan time.Time
		if delay > 0 {
			timer = time.NewTimer(delay)
			deadline = timer.C
		}
		select {
		case <-changed:
		case <-deadline:
		case <-ctx.Done():
		}
		if timer != nil {
			timer.Stop()
		}
	}
	var once sync.Once
	return func() {
		once.Do(func() {
			limiter.mu.Lock()
			limiter.active--
			gate.busy = false
			if !background {
				limiter.lastForeground = time.Now()
			}
			limiter.notifyLocked()
			limiter.mu.Unlock()
		})
	}, nil
}

func (limiter *requestLimiter) observe(request *http.Request, response *http.Response) {
	host := strings.ToLower(request.URL.Hostname())
	challenged := strings.EqualFold(response.Header.Get("Cf-Mitigated"), "challenge")
	limiter.mu.Lock()
	if response.StatusCode == http.StatusForbidden && !challenged {
		limiter.forbiddenStreaks[host]++
	} else {
		delete(limiter.forbiddenStreaks, host)
	}
	repeatedlyForbidden := limiter.forbiddenStreaks[host] >= forbiddenStreakLimit
	limiter.mu.Unlock()
	if response.StatusCode != http.StatusTooManyRequests && !challenged && !repeatedlyForbidden {
		return
	}
	limiter.observeBlock(request, response)
}

func (limiter *requestLimiter) observeMedia(request *http.Request, response *http.Response) {
	if response.StatusCode == http.StatusForbidden && !strings.EqualFold(response.Header.Get("Cf-Mitigated"), "challenge") {
		return
	}
	limiter.observe(request, response)
}

func (limiter *requestLimiter) observeBlock(request *http.Request, response *http.Response) {
	delay := time.Minute
	if seconds, err := strconv.Atoi(response.Header.Get("Retry-After")); err == nil && seconds > 0 {
		delay = time.Duration(seconds) * time.Second
	} else if until, err := http.ParseTime(response.Header.Get("Retry-After")); err == nil && time.Until(until) > 0 {
		delay = time.Until(until)
	}
	if delay > 30*time.Minute {
		delay = 30 * time.Minute
	}
	host := strings.ToLower(request.URL.Hostname())
	limiter.mu.Lock()
	backoffs := limiter.backoffs
	if background, _ := request.Context().Value(BackgroundCatalogKey{}).(bool); background && response.StatusCode != http.StatusTooManyRequests {

		backoffs = limiter.backgroundBackoffs
	}
	backoffs[host] = &RequestBackoff{host: host, until: time.Now().Add(delay), status: response.StatusCode}
	limiter.blockedUrls[host] = request.URL.String()
	limiter.notifyLocked()
	limiter.mu.Unlock()
}

type limitedResponseBody struct {
	io.ReadCloser
	release func()
}

func (body *limitedResponseBody) Close() error {
	err := body.ReadCloser.Close()
	body.release()
	return err
}

func (d *Downloader) doCatalogRequestWithTimeout(request *http.Request, timeout time.Duration) (*http.Response, error) {
	return d.doPreparedCatalogRequest(request, timeout, nil)
}

func (d *Downloader) doPreparedCatalogRequest(request *http.Request, timeout time.Duration, prepare func(*http.Request)) (*http.Response, error) {
	if background, _ := request.Context().Value(BackgroundCatalogKey{}).(bool); background && (timeout <= 0 || timeout > 8*time.Second) {
		timeout = 8 * time.Second
	}
	release, err := d.limiter.acquire(request.Context(), request)
	if err != nil {
		return nil, err
	}
	cancel := func() {}
	if timeout > 0 {
		var ctx context.Context
		ctx, cancel = context.WithTimeout(request.Context(), timeout)
		request = request.WithContext(ctx)
	}
	if prepare != nil {
		prepare(request)
	}
	response, err := d.client.Do(request)
	if err != nil {
		cancel()
		release()
		return nil, err
	}
	d.limiter.observe(request, response)
	response.Body = &limitedResponseBody{ReadCloser: response.Body, release: func() { cancel(); release() }}
	return response, nil
}
