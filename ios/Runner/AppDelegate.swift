import Flutter
import UIKit
import DuanjuCore
import CFNetwork
import AVFoundation
import MediaPlayer
import WebKit
import Photos

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var originalBrightness: CGFloat?
  private let volumeView = MPVolumeView(frame: CGRect(x: -100, y: -100, width: 1, height: 1))
  private var keepAlivePlayer: AVAudioPlayer?

  /// 下载时的后台保活：循环播一段静音音频。
  /// iOS 切后台几秒后会挂起整个进程，Go 的下载线程也一起停；只有持有一条
  /// 正在播放的音频通道才能一直在后台跑。
  /// 注意两点（踩过的坑）：
  ///   1. 音频会话必须独占，不能带 .mixWithOthers —— 混音时系统不认为
  ///      App「正在播放音频」，照样挂起，保活等于没做。
  ///   2. 不要靠 volume=0 静音，音量归零也可能被判定为没有实际输出。
  ///   3. 全零 PCM 在 iOS 16+ 上也可能被判为「没有实际音频输出」而挂起
  ///      （用户实测：切后台进度不动、切回前台才飞速跑完）。现在改成振幅
  ///      ±1 的极小幅值方波（约 -90dB），音量保持 1，人耳听不到但系统认。
  /// 返回 {ok, error}：失败原因要回给 Dart 记进日记，不能再静默吞掉。
  @discardableResult
  private func setDownloadKeepAlive(_ enabled: Bool) -> [String: Any] {
    let session = AVAudioSession.sharedInstance()
    if !enabled {
      keepAlivePlayer?.stop()
      keepAlivePlayer = nil
      try? session.setActive(false, options: [.notifyOthersOnDeactivation])
      return ["ok": true, "error": ""]
    }
    if keepAlivePlayer?.isPlaying == true { return ["ok": true, "error": ""] }
    do {
      try session.setCategory(.playback, mode: .default, options: [])
      try session.setActive(true)
    } catch {
      return ["ok": false, "error": "音频会话激活失败：\(error.localizedDescription)"]
    }
    do {
      let player = try AVAudioPlayer(data: Self.silentWav(seconds: 2))
      player.numberOfLoops = -1
      player.volume = 1
      player.prepareToPlay()
      keepAlivePlayer = player
      if !player.play() {
        keepAlivePlayer = nil
        return ["ok": false, "error": "静音音频 play() 返回 false"]
      }
    } catch {
      return ["ok": false, "error": "静音音频创建失败：\(error.localizedDescription)"]
    }
    return ["ok": true, "error": ""]
  }

  /// 进后台时补一次激活：音频会话可能刚被系统释放或被来电打断，
  /// 不重新激活的话保活会在后台断掉。
  /// 本工程启用了 UIScene，UIApplicationDelegate 的 applicationDidEnterBackground
  /// 不会被系统调用，所以改听通知（两种都听，非 Scene 场景也覆盖）。
  @objc private func reactivateKeepAlive() {
    guard let player = keepAlivePlayer else { return }
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .default, options: [])
    try? session.setActive(true)
    if !player.isPlaying { player.play() }
  }

  /// 生成一段 2 秒「近静音」WAV（16bit 单声道 44.1kHz）。
  ///
  /// ⚠️ 不能用全 0 的纯数字静音：iOS 16+ 会把「没有任何音频输出」的播放判定为
  /// 无效后台音频，几分钟后仍把进程挂起（下载线程跟着停，表现为切后台进度不动、
  /// 切回前台立刻恢复并飞速下完）。这里填充振幅 ±1 的极小幅值方波
  /// （约 -90dB，人耳完全听不到，但系统认为确实在输出音频）。
  private static func silentWav(seconds: Double) -> Data {
    let sampleRate = 44100
    let frames = Int(Double(sampleRate) * seconds)
    let dataSize = frames * 2
    var data = Data(capacity: 44 + dataSize)
    func put<T: FixedWidthInteger>(_ value: T) {
      var little = value.littleEndian
      withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
    data.append(contentsOf: Array("RIFF".utf8))
    put(UInt32(36 + dataSize))
    data.append(contentsOf: Array("WAVE".utf8))
    data.append(contentsOf: Array("fmt ".utf8))
    put(UInt32(16))
    put(UInt16(1))
    put(UInt16(1))
    put(UInt32(sampleRate))
    put(UInt32(sampleRate * 2))
    put(UInt16(2))
    put(UInt16(16))
    data.append(contentsOf: Array("data".utf8))
    put(UInt32(dataSize))
    // ±1 交替采样：既不是数字静音，又低到听不见
    var samples = [Int16](repeating: 0, count: frames)
    for index in 0..<frames {
      samples[index] = (index % 2 == 0) ? 1 : -1
    }
    samples.withUnsafeBufferPointer { buffer in
      data.append(Data(buffer: buffer))
    }
    return data
  }

  private var keyWindow: UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  private var screen: UIScreen? { keyWindow?.screen }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    ZgjEnsureCoreLinked()
    for name in [
      UIApplication.didEnterBackgroundNotification,
      UIScene.didEnterBackgroundNotification,
      AVAudioSession.interruptionNotification,
    ] {
      NotificationCenter.default.addObserver(
        self,
        selector: #selector(reactivateKeepAlive),
        name: name,
        object: nil
      )
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceSettings") {
      let channel = FlutterMethodChannel(name: "duanju/device", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        if call.method == "battery" {
          let device = UIDevice.current
          device.isBatteryMonitoringEnabled = true
          guard device.batteryLevel >= 0 else {
            result(nil)
            return
          }
          result(["level": Int((device.batteryLevel * 100).rounded()),
                  "charging": device.batteryState == .charging || device.batteryState == .full])
          return
        }
        if call.method == "backgroundKeepAlive" {
          result(self.setDownloadKeepAlive(call.arguments as? Bool ?? false))
          return
        }
        let arguments = call.arguments as? [String: Any]
        switch call.method {
        case "challenge":
          // 站点人机验证：开一个真正的 WKWebView 过 Cloudflare 挑战，
          // 拿到 cf_clearance 与它自己的 UA 回给 Dart，再由 Dart 交给 Go 模块。
          guard let urlText = arguments?["url"] as? String,
                let address = URL(string: urlText) else {
            result(nil)
            return
          }
          let host = (arguments?["host"] as? String) ?? address.host ?? ""
          ChallengeWebView.shared.solve(url: address, host: host) { cookie, agent in
            guard let cookie, !cookie.isEmpty else {
              result(nil)
              return
            }
            result(["cookie": cookie, "ua": agent ?? ""])
          }
          return
        case "webFetch":
          // 用验证过的 WebView 抓页面，指纹与过验证那次一致，绕开 Go 客户端被拦的问题。
          guard let urlText = arguments?["url"] as? String,
                let address = URL(string: urlText) else {
            result(nil)
            return
          }
          let host = (arguments?["host"] as? String) ?? address.host ?? ""
          ChallengeWebView.shared.webFetch(url: address, host: host) { html in
            result(html)
          }
          return
        case "silentChallenge":
          // 后台静默过验证：不弹窗，离屏 WebView 自己把挑战跑完，拿到凭据就回传。
          guard let urlText = arguments?["url"] as? String,
                let address = URL(string: urlText) else {
            result(nil)
            return
          }
          let host = (arguments?["host"] as? String) ?? address.host ?? ""
          ChallengeWebView.shared.silentSolve(url: address, host: host) { cookie, agent in
            guard let cookie, !cookie.isEmpty else {
              result(nil)
              return
            }
            result(["cookie": cookie, "ua": agent ?? ""])
          }
          return
        case "softTick":
          // 切页轻震：.soft 是 iOS 最轻的一档反馈，比 selection 更柔、更短，
          // 用于分类滑动每次越过一个页的触感，避免连滑时"咚咚"吵。
          if #available(iOS 13.0, *) {
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.impactOccurred()
          } else {
            let generator = UISelectionFeedbackGenerator()
            generator.selectionChanged()
          }
          result(nil)
          return
        case "getBrightness":
          result(self.screen.map { Double($0.brightness) })
          return
        case "setBrightness":
          guard let screen = self.screen, let value = arguments?["brightness"] as? Double else {
            result(nil)
            return
          }
          if self.originalBrightness == nil { self.originalBrightness = screen.brightness }
          screen.brightness = CGFloat(min(max(value, 0.01), 1))
          result(true)
          return
        case "resetBrightness":
          if let original = self.originalBrightness { self.screen?.brightness = original }
          self.originalBrightness = nil
          result(true)
          return
        case "volume":
          result(Double(AVAudioSession.sharedInstance().outputVolume))
          return
        case "setVolume":
          if let value = arguments?["volume"] as? Double {
            if self.volumeView.superview == nil { self.keyWindow?.addSubview(self.volumeView) }
            let slider = self.volumeView.subviews.first { $0 is UISlider } as? UISlider
            slider?.value = Float(min(max(value, 0), 1))
          }
          result(nil)
          return
        case "saveVideoToPhotos":
          // 把已下载的视频写进系统相册。只请求「添加」权限，无需读取整个相册。
          guard let source = arguments?["source"] as? String,
                FileManager.default.fileExists(atPath: source) else {
            result("找不到视频文件")
            return
          }
          let url = URL(fileURLWithPath: source)
          PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
              result("没有相册权限，请在系统设置里允许")
              return
            }
            PHPhotoLibrary.shared().performChanges({
              PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
              DispatchQueue.main.async {
                result(success ? nil : (error?.localizedDescription ?? "保存失败"))
              }
            }
          }
          return
        case "openVideoWith":
          // 用系统分享面板打开：里面包含「存储到文件」以及其他支持 mp4 的 App。
          guard let source = arguments?["source"] as? String,
                FileManager.default.fileExists(atPath: source) else {
            result("找不到视频文件")
            return
          }
          DispatchQueue.main.async {
            guard let root = self.keyWindow?.rootViewController else {
              result("无法打开分享面板")
              return
            }
            let activity = UIActivityViewController(
              activityItems: [URL(fileURLWithPath: source)],
              applicationActivities: nil
            )
            // iPad 上分享面板需要锚定来源位置，否则会崩溃。
            if let popover = activity.popoverPresentationController {
              popover.sourceView = root.view
              popover.sourceRect = CGRect(
                x: root.view.bounds.midX, y: root.view.bounds.midY, width: 1, height: 1
              )
              popover.permittedArrowDirections = []
            }
            activity.completionHandler = { _, _ in result(nil) }
            root.present(activity, animated: true)
          }
          return
        default:
          break
        }
        guard call.method == "systemProxy" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] ?? [:]
        func address(_ prefix: String) -> String {
          guard (settings["\(prefix)Enable"] as? NSNumber)?.boolValue == true,
                let host = settings["\(prefix)Proxy"] as? String,
                let port = settings["\(prefix)Port"] as? NSNumber,
                !host.isEmpty, port.intValue > 0 else { return "" }
          let name = host.contains(":") ? "[\(host)]" : host
          return "http://\(name):\(port.intValue)"
        }
        let http = address("HTTP")
        let https = address("HTTPS")
        result(["http": http, "https": https.isEmpty ? http : https,
                "bypass": settings["ExceptionsList"] as? [String] ?? [],
                "pac": (settings["ProxyAutoConfigEnable"] as? NSNumber)?.boolValue == true])
      }
    }
  }
}

/// 应用内的站点验证页面。
///
/// Cloudflare 的托管挑战要执行 JS，纯 HTTP 客户端拿不到 cf_clearance。
/// 这里用 WKWebView 真的把站点打开，等标题不再是「Just a moment / 请稍候」、
/// 且 cookie 里出现 cf_clearance 之后，把 cookie 串和 navigator.userAgent
/// 一起交回去——cf_clearance 绑 UA，后续请求必须用同一串 UA。
///
/// 早先的实现用自建 UIWindow 悬浮在 Flutter 之上，会在一秒左右被系统收回
/// （key window 被 Flutter 抢回去），看起来就是「弹一下自动缩回」。改成
/// 从 Flutter 根控制器模态弹出，并由用户点「完成」兜底，不再自动消失。
private final class ChallengeHostController: UIViewController {
  override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

final class ChallengeWebView: NSObject, WKNavigationDelegate {
  static let shared = ChallengeWebView()

  private var controller: UIViewController?
  private var webView: WKWebView?
  private var statusLabel: UILabel?
  private var host = ""
  private var target: URL?
  private var completion: ((String?, String?) -> Void)?
  private var poll: Timer?
  private var deadline: Date?
  private var finished = false

  /// 验证通过的 WKWebView 按 host 常驻。Cloudflare 的放行绑着整条浏览器指纹
  /// （TLS/JS/HTTP2），Go 的 tls-client 模拟不出来。同一台 WebView 再发 fetch 才
  /// 能和「过验证那次」的指纹完全一致——这正是 iDuanJu 复用 WebView 取页的做法。
  private var solved: [String: WKWebView] = [:]
  private var solvedOrder: [String] = []
  private let maxSolvedWebViews = 3

  /// 用一个已验证的 WebView 抓页面 HTML。若该 host 还没有常驻 WebView，
  /// 就用持久化 cookie store 新建一台（验证 cookie 已同步进去），加载目标页后取文本。
  func webFetch(url: URL, host: String, completion: @escaping (String?) -> Void) {
    DispatchQueue.main.async {
      let key = Self.hostKey(host)
      // 同 registrable domain 的验证 WebView 也复用：www 验证完去抓 m/www
      // 子域时，cookie 虽然共享，但 TLS/JS 指纹只有原来那台 WebView 对得上。
      let cachedKey = self.solved[key] != nil
        ? key
        : self.solved.keys.first { candidate in
            key == candidate || key.hasSuffix("." + candidate)
              || candidate.hasSuffix("." + key)
          }
      let web: WKWebView
      if let cachedKey, let cached = self.solved[cachedKey] {
        web = cached
      } else {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        self.harden(config)
        web = WKWebView(frame: .zero, configuration: config)
        // 新建的 WebView 也要进窗口层级（放在屏幕外）：不在窗口里的
        // WKWebView 同样会被系统挂起 JS，fetch 永远拿不到结果。
        if let window = Self.keyWindow() {
          web.frame = CGRect(
            x: -window.bounds.width - 40,
            y: 0,
            width: window.bounds.width,
            height: window.bounds.height
          )
          window.insertSubview(web, at: 0)
        }
        self.retain(web, for: key)
      }
      // 用页面上下文里的 fetch 取原始 HTML：和验证同 origin、同 cookie、同指纹。
      // 目标页若还没加载，先 load 一次；onFinish 后再取。
      self.fetchPage(web, url: url, completion: completion)
    }
  }

  /// 常驻 WebView 只保留最近验证过的几台，避免验证站点越多内存越大。
  private func retain(_ web: WKWebView, for key: String) {
    solvedOrder.removeAll { $0 == key }
    solvedOrder.append(key)
    solved[key] = web
    while solvedOrder.count > maxSolvedWebViews {
      let oldest = solvedOrder.removeFirst()
      solved[oldest]?.removeFromSuperview()
      solved[oldest] = nil
    }
  }

  private static func hostKey(_ host: String) -> String {
    var key = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
    if key.hasPrefix("www.") { key = String(key.dropFirst(4)) }
    return key
  }

  /// 关掉自动播放与脚本开窗权限。成人站的广告会用 WebView 拉起系统全屏播放器，
  /// 那层播放器浮在所有界面之上，跟当前在哪个页、哪个站源都无关，关掉还会再来。
  private func harden(_ config: WKWebViewConfiguration) {
    config.mediaTypesRequiringUserActionForPlayback = .all
    config.allowsInlineMediaPlayback = true
    config.preferences.javaScriptCanOpenWindowsAutomatically = false
    // 光靠 mediaTypesRequiringUserActionForPlayback 挡不住：用户在验证页点了
    // 勾选框就有了手势，广告脚本随后的 video.play() 变成「合法」，无 playsinline
    // 时直接进系统全屏播放器，浮在所有界面之上，验证完 park 页面也收不回来。
    // 在文档起始把媒体元素的 play()/load() 置空、webkitEnterFullscreen 置空，
    // 从源头掐断自动播放与全屏。三处建 WebView 都走 harden，统一生效。
    // 不影响 Cloudflare 勾选验证（它是图片点击，不依赖 <video>）。
    let noAutoPlay = WKUserScript(
      source: """
      (function () {
        function neutralize(v) {
          try {
            v.removeAttribute('autoplay');
            v.autoplay = false;
            v.muted = true;
            v.pause();
            v.setAttribute('playsinline', '');
            v.setAttribute('webkit-playsinline', '');
          } catch (e) {}
        }
        function patch(proto) {
          if (!proto) return;
          ['play', 'load', 'webkitEnterFullscreen', 'webkitEnterFullScreen',
           'requestFullscreen'].forEach(function (m) {
            if (typeof proto[m] === 'function') {
              proto[m] = function () {
                neutralize(this);
                return m === 'play' ? Promise.resolve() : undefined;
              };
            }
          });
        }
        patch(window.HTMLMediaElement && HTMLMediaElement.prototype);
        patch(window.HTMLVideoElement && HTMLVideoElement.prototype);
        document.addEventListener('DOMContentLoaded', function () {
          Array.prototype.forEach.call(
            document.querySelectorAll('video,audio'), neutralize);
        }, true);
        setInterval(function () {
          Array.prototype.forEach.call(
            document.querySelectorAll('video[autoplay],audio[autoplay]'), neutralize);
        }, 500);
      })();
      """,
      injectionTime: .atDocumentStart,
      forMainFrameOnly: false
    )
    config.userContentController.addUserScript(noAutoPlay)
  }

  /// 把 WebView 停到空白页：页面脚本与广告随之停止，WebView 本体（cookie 会话、
  /// TLS/JS 指纹）仍保留，下次 webFetch 重新导航到目标页即可。
  private func park(_ web: WKWebView) {
    web.stopLoading()
    web.load(URLRequest(url: URL(string: "about:blank")!))
  }

  private static func keyWindow() -> UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  private func fetchPage(_ web: WKWebView, url: URL, completion: @escaping (String?) -> Void) {
    // callAsyncJavaScript 在页面 world 执行 fetch，带上同源 cookie；返回的是原始文本，
    // 交给 Go 模块按服务端 HTML 解析（和验证前模块拿到的结构一致）。
    // callAsyncJavaScript 把这段作为 async 函数体执行并取返回值，
    // 所以必须用 return 返回文本；直接写 IIFE 不 return 会得到 undefined。
    let js = """
    try {
      const r = await fetch(u, {credentials: 'include', cache: 'no-store'});
      return await r.text();
    } catch (e) { return ''; }
    """
    func doFetch(_ attempt: Int = 0) {
      // 用 async/await 形式（该 SDK 下 callAsyncJavaScript 只有这个重载，
      // 不接受 completionHandler 闭包/尾随闭包）。结果可能不是 String，做两级转换。
      Task { @MainActor in
        let value = try? await web.callAsyncJavaScript(
          js, arguments: ["u": url.absoluteString], in: nil, contentWorld: .page
        )
        let html = (value as? String) ?? (value as? NSNumber)?.stringValue ?? ""
        // 91porn 这类站点的 Cloudflare 托管挑战实测要 18~24 秒才放行。
        // fetch 可能拿到「请稍候」挑战页：旧版直接把它当正文存进 Go 页缓存，
        // 模块按服务端 HTML 解析必然失败，界面就一直报 403 / 反复提示验证。
        // 识别到挑战页就再等一轮重取，直到拿到真实正文。
        let head = String(html.prefix(8000)).lowercased()
        let challenge = head.contains("cf_chl_opt") || head.contains("cf-chl-opt")
          || head.contains("just a moment") || head.contains("请稍候")
          || head.contains("challenge-platform") || head.contains("attention required")
        // 最多补取 8 轮（12 秒）：加上 waitAndFetch 的 45 秒仍在 Dart 60 秒超时内。
        if challenge && attempt < 8 {
          try? await Task.sleep(nanoseconds: 1_500_000_000)
          doFetch(attempt + 1)
          return
        }
        completion(html.isEmpty ? nil : html)
        // 取完页不再 park 回 about:blank（2026-12-10）：
        // park 会把 web.url.host 清空，下次 webFetch 的 sameHost 判断必然为 false，
        // 于是每次取页都要 web.load() + waitAndFetch() 等标题脱离挑战态（最长 45 秒），
        // 表现成「进详情页缓冲变久、播放不秒播」。常驻 WebView 停在目标页，
        // 后续 fetch 走同源快速路径（带得上 cf_clearance），取页从数秒降到毫秒级。
        // 广告问题由 harden() 在文档起始注入的禁播/禁全屏脚本从源头掐断，
        // 无需再靠 park 兜底。
      }
    }
    func waitAndFetch(_ tries: Int) {
      // 旧版只等 web.isLoading，最多 50×0.3=15 秒就开始取页，挑战还没过。
      // 改成标题脱离挑战态再取，上限 150×0.3=45 秒，和 doFetch 的重试叠加
      // 覆盖 91porn 实测的 24 秒挑战窗口。
      if tries >= 150 {
        doFetch()
        return
      }
      web.evaluateJavaScript("document.title") { value, _ in
        let title = ((value as? String) ?? "").lowercased()
        let waiting = ["just a moment", "请稍候", "請稍候", "attention required", "checking", "verifying"]
          .contains { title.contains($0) }
        if !web.isLoading && !waiting && !title.isEmpty {
          doFetch()
        } else {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            waitAndFetch(tries + 1)
          }
        }
      }
    }
    // fetch 必须和目标同源才带得上 cf_clearance。常驻的验证 WebView 通常就在
    // 该 host 上；若不在（比如验证的是主域、要抓的是镜像），先导航过去再取。
    let sameHost = web.url?.host?.lowercased() == url.host?.lowercased()
    if sameHost {
      doFetch()
    } else {
      web.load(URLRequest(url: url))
      waitAndFetch(0)
    }
  }

  /// 后台静默过验证：不弹窗，离屏 WebView 打开站点，等 Cloudflare 放行。
  ///
  /// 和手动「去验证」走同一台 WebView 与同一份 cookie 库，区别只是不显示界面：
  /// 站点一旦不再停在挑战页且拿到了 cf_clearance，就把凭据交回去，模块接着用。
  /// 超时（默认 25 秒）就回 nil，由界面退回手动验证。
  func silentSolve(
    url: URL,
    host: String,
    // 91porn 实测 CF 挑战要 18~24 秒才拿到 cf_clearance，25 秒会提前放弃，
    // 退回手动验证后又因为同样原因反复循环，这里给足 60 秒。
    timeout: TimeInterval = 60,
    completion: @escaping (String?, String?) -> Void
  ) {
    DispatchQueue.main.async {
      let key = Self.hostKey(host)
      let web: WKWebView
      let cachedKey = self.solved[key] != nil
        ? key
        : self.solved.keys.first { candidate in
            key == candidate || key.hasSuffix("." + candidate)
              || candidate.hasSuffix("." + key)
          }
      if let cachedKey, let cached = self.solved[cachedKey] {
        web = cached
      } else {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        self.harden(config)
        web = WKWebView(frame: .zero, configuration: config)
        if let window = Self.keyWindow() {
          web.frame = CGRect(
            x: -window.bounds.width - 40, y: 0,
            width: window.bounds.width, height: window.bounds.height
          )
          window.insertSubview(web, at: 0)
        }
        self.retain(web, for: key)
      }

      let hosts = Set(
        [host, url.host ?? ""]
          .map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
          .filter { !$0.isEmpty }
      )
      let deadline = Date().addingTimeInterval(timeout)
      var finished = false

      // 拿到凭据（或超时）后立刻停到空白页：隐藏的 WebView 不能留着跑页面脚本，
      // 上一版「突然弹出系统播放器的直播广告」就是那么来的。
      func finish(_ cookie: String?, _ agent: String?) {
        guard !finished else { return }
        finished = true
        self.park(web)
        completion(cookie, agent)
      }

      web.load(URLRequest(url: url))

      func poll() {
        guard !finished else { return }
        let waiting = ["just a moment", "请稍候", "請稍候", "attention required", "checking", "verifying"]
        web.evaluateJavaScript("document.title") { value, _ in
          let title = ((value as? String) ?? "").lowercased()
          let blocked = title.isEmpty || waiting.contains { title.contains($0) }
          WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            guard !finished else { return }
            let mine = cookies.filter { cookie in
              let domain = cookie.domain.lowercased()
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
              guard !domain.isEmpty else { return false }
              return hosts.contains { candidate in
                candidate == domain || candidate.hasSuffix("." + domain)
                  || domain.hasSuffix("." + candidate)
              }
            }
            let hasClearance = mine.contains { $0.name == "cf_clearance" }
            if !blocked && hasClearance {
              let header = mine.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
              web.evaluateJavaScript("navigator.userAgent") { agent, _ in
                finish(header, agent as? String)
              }
              return
            }
            if Date() >= deadline {
              finish(nil, nil)
              return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { poll() }
          }
        }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { poll() }
    }
  }

  func solve(url: URL, host: String, completion: @escaping (String?, String?) -> Void) {
    DispatchQueue.main.async {
      // 已经在验证中：把窗口提到前面，复用同一次会话，不重复弹。
      if self.controller != nil {
        self.completion = completion
        self.target = url
        self.host = host
        self.finished = false
        self.deadline = Date().addingTimeInterval(180)
        self.startPolling()
        self.webView?.load(URLRequest(url: url))
        return
      }
      guard let presenter = self.topController() else {
        completion(nil, nil)
        return
      }
      self.host = host
      self.target = url
      self.completion = completion
      self.finished = false
      self.deadline = Date().addingTimeInterval(180)

      let background = UIColor(red: 0.043, green: 0.043, blue: 0.055, alpha: 1)
      let elevated = UIColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1)
      let root = ChallengeHostController()
      root.view.backgroundColor = background
      root.overrideUserInterfaceStyle = .dark
      root.modalPresentationStyle = .fullScreen

      let bar = UIView()
      bar.translatesAutoresizingMaskIntoConstraints = false
      bar.backgroundColor = elevated
      let hairline = UIView()
      hairline.translatesAutoresizingMaskIntoConstraints = false
      hairline.backgroundColor = UIColor.white.withAlphaComponent(0.08)
      let title = UILabel()
      title.translatesAutoresizingMaskIntoConstraints = false
      title.text = "站点验证"
      title.font = .systemFont(ofSize: 18, weight: .semibold)
      title.textColor = .white
      let close = UIButton(type: .system)
      close.translatesAutoresizingMaskIntoConstraints = false
      var closeConfig = UIButton.Configuration.plain()
      closeConfig.image = UIImage(systemName: "xmark")
      closeConfig.baseForegroundColor = UIColor.white.withAlphaComponent(0.92)
      close.configuration = closeConfig
      close.addTarget(self, action: #selector(self.cancelTapped), for: .touchUpInside)
      let done = UIButton(type: .system)
      done.translatesAutoresizingMaskIntoConstraints = false
      var doneConfig = UIButton.Configuration.filled()
      var doneTitle = AttributedString("完成")
      doneTitle.font = .systemFont(ofSize: 15, weight: .semibold)
      doneConfig.attributedTitle = doneTitle
      doneConfig.baseBackgroundColor = UIColor.white.withAlphaComponent(0.92)
      doneConfig.baseForegroundColor = UIColor.black
      doneConfig.cornerStyle = .capsule
      doneConfig.contentInsets = NSDirectionalEdgeInsets(
        top: 8, leading: 18, bottom: 8, trailing: 18)
      done.configuration = doneConfig
      done.addTarget(self, action: #selector(self.doneTapped), for: .touchUpInside)
      bar.addSubview(title)
      bar.addSubview(close)
      bar.addSubview(done)
      bar.addSubview(hairline)

      let status = UILabel()
      status.translatesAutoresizingMaskIntoConstraints = false
      status.text = "正在打开站点，若出现勾选框请点一下…"
      status.font = .systemFont(ofSize: 13)
      status.textColor = UIColor(red: 0.56, green: 0.56, blue: 0.58, alpha: 1)
      status.numberOfLines = 2
      status.textAlignment = .center
      status.backgroundColor = background

      let config = WKWebViewConfiguration()
      // 用默认（持久化）存储：验证拿到的 cookie 与后续 WebKit 请求共用同一份。
      config.websiteDataStore = .default()
      self.harden(config)
      let web = WKWebView(frame: .zero, configuration: config)
      web.translatesAutoresizingMaskIntoConstraints = false
      web.navigationDelegate = self
      web.allowsBackForwardNavigationGestures = false
      web.isOpaque = false
      web.backgroundColor = background
      web.scrollView.backgroundColor = background
      root.view.addSubview(bar)
      root.view.addSubview(status)
      root.view.addSubview(web)
      let safe = root.view.safeAreaLayoutGuide
      NSLayoutConstraint.activate([
        bar.topAnchor.constraint(equalTo: safe.topAnchor),
        bar.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
        bar.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
        bar.heightAnchor.constraint(equalToConstant: 56),
        close.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 14),
        close.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        close.widthAnchor.constraint(equalToConstant: 38),
        close.heightAnchor.constraint(equalToConstant: 38),
        title.leadingAnchor.constraint(equalTo: close.trailingAnchor, constant: 6),
        title.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        done.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -16),
        done.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        done.heightAnchor.constraint(equalToConstant: 38),
        hairline.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
        hairline.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
        hairline.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
        hairline.heightAnchor.constraint(equalToConstant: 1),
        status.topAnchor.constraint(equalTo: bar.bottomAnchor),
        status.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
        status.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
        status.heightAnchor.constraint(equalToConstant: 40),
        web.topAnchor.constraint(equalTo: status.bottomAnchor),
        web.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
        web.trailingAnchor.constraint(equalTo: root.view.trailingAnchor),
        web.bottomAnchor.constraint(equalTo: root.view.bottomAnchor),
      ])
      self.webView = web
      self.statusLabel = status
      self.controller = root
      presenter.present(root, animated: true)
      web.load(URLRequest(url: url))
      self.startPolling()
    }
  }

  private func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    var current = scene?.windows.first { $0.isKeyWindow }?.rootViewController
      ?? scene?.windows.first?.rootViewController
    while let next = current?.presentedViewController, !next.isBeingDismissed {
      current = next
    }
    return current
  }

  private func startPolling() {
    poll?.invalidate()
    poll = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
      self?.check(auto: true)
    }
  }

  private func note(_ text: String) {
    DispatchQueue.main.async { self.statusLabel?.text = text }
  }

  @objc private func cancelTapped() { finish(nil, nil) }

  @objc private func doneTapped() { check(auto: false) }

  /// 检查页面状态。auto=true 时只在确实拿到通行 cookie 后才自动收尾，
  /// 不会因为标题短暂为空就把页面关掉。
  private func check(auto: Bool) {
    guard let web = webView else { return }
    if auto, let limit = deadline, Date() > limit {
      finish(nil, nil)
      return
    }
    web.evaluateJavaScript("document.title") { [weak self] value, _ in
      guard let self else { return }
      let title = ((value as? String) ?? "").lowercased()
      let waiting = title.isEmpty || title.contains("just a moment") || title.contains("请稍候")
        || title.contains("請稍候") || title.contains("attention required")
        || title.contains("checking") || title.contains("verifying")
      // 手动点「完成」也不能在挑战页还没过的时候收尾，否则会把无效
      // cookie 存下来，表现就是验证完仍然一直 403、怎么点都没内容。
      if waiting {
        self.note("验证还没完成，请等页面跳转后再点「完成」")
        return
      }
      self.harvest(manual: !auto)
    }
  }

  /// 把本站 cookie 全量取出来。cf_clearance 必须有；手动点「完成」时
  /// 就算没有也照样回传（可能该站用的是别的校验 cookie）。
  private func harvest(manual: Bool) {
    guard let web = webView else { return }
    let host = self.host
    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
      guard let self else { return }
      let hosts = Set(
        [host, web.url?.host ?? ""]
          .map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
          .filter { !$0.isEmpty }
      )
      let mine = cookies.filter { cookie in
        let domain = cookie.domain.lowercased().trimmingCharacters(
          in: CharacterSet(charactersIn: ".")
        )
        guard !domain.isEmpty else { return false }
        return hosts.contains { candidate in
          candidate == domain
            || candidate.hasSuffix("." + domain)
            || domain.hasSuffix("." + candidate)
        }
      }
      let hasClearance = mine.contains { $0.name == "cf_clearance" }
      // 自动收尾只认 Cloudflare 的通行 cookie；手动点「完成」时放宽，
      // 让 hCaptcha / PerimeterX 这类非 CF 的校验也能把 cookie 存下来。
      if !manual && !hasClearance {
        self.note("已过验证页，正在等待通行 cookie…")
        return
      }
      guard !mine.isEmpty else {
        if manual {
          self.note("没有拿到任何 cookie，请确认页面已正常打开后再点「完成」")
        }
        return
      }
      // 自动轮询只提示、不替用户收尾：91 这类站会先出年龄确认页，
      // 旧 cookie 已经存在时若自动 finish，页面 0.5 秒就消失，用户根本
      // 来不及点「我已满 18 岁」。统一由用户点「完成」再收尾。
      if !manual {
        self.note("已检测到通行 cookie，请点右上角「完成」继续")
        return
      }
      let header = mine.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
      web.evaluateJavaScript("navigator.userAgent") { agent, _ in
        self.finish(header, agent as? String)
      }
    }
  }

  private func finish(_ cookie: String?, _ agent: String?) {
    guard !finished else { return }
    finished = true
    poll?.invalidate()
    poll = nil
    let callback = completion
    completion = nil
    let page = controller
    let web = webView
    // 拿到通行 cookie 就说明这台 WebView 过了验证，留着复用它的指纹取页。
    // 从验证页视图里摘出来、垫到 keyWindow 底层保活（离屏后 WKWebView 的
    // 渲染与 JS 上下文可能被系统回收，垫在底层既不被看见也不会被收走）。
    if cookie != nil, let web = web {
      let key = Self.hostKey(host)
      // 同一 host 若已有旧的常驻 WebView，先移除，避免叠加。
      solved[key]?.removeFromSuperview()
      if let window = Self.keyWindow() {
        // 放到屏幕外而不是用 alpha 0.01：iOS 会对几乎透明的 WebView 暂停
        // 或节流 JS，导致之后 callAsyncJavaScript 取不到任何内容。
        web.frame = CGRect(
          x: -window.bounds.width - 40,
          y: 0,
          width: window.bounds.width,
          height: window.bounds.height
        )
        web.alpha = 1
        web.isUserInteractionEnabled = false
        window.insertSubview(web, at: 0)
      }
      web.navigationDelegate = nil
      retain(web, for: key)
      // 抓完 cookie 就把页面清掉：站点的广告会在这台常驻 WebView 里一直播下去，
      // 还会借它拉起系统全屏播放器（浮在所有界面之上，关掉过几秒又弹回来）。
      // WebView 本身留着，指纹会话不丢，下次 webFetch 重新导航即可。
      park(web)
    } else {
      web?.stopLoading()
      web?.navigationDelegate = nil
    }
    webView = nil
    statusLabel = nil
    controller = nil
    page?.dismiss(animated: true) {
      callback?(cookie, agent)
    }
    if page == nil { callback?(cookie, agent) }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    // 有的站点验证通过后标题不变，这里也主动探一次 cookie。
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
      self?.check(auto: true)
    }
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    // 挑战页本身会触发一次中断式导航，不能当成失败直接退出。
    if (error as NSError).code == NSURLErrorCancelled { return }
    note("页面加载中断：\((error as NSError).localizedDescription)")
  }
}
