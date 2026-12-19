import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'browser_challenge_windows.dart';
import 'core_bridge.dart';
import 'haptics.dart';

class AppDevice {
  const AppDevice({this.television = false, this.version = ''});
  final bool television;
  final String version;
  static const channel = MethodChannel('duanju/device');

  /// Windows：输入框获得焦点时恢复默认输入法上下文。
  /// 规避 Flutter 3.47 的 IME bug（flutter#190042）：窗口重新获得焦点后
  /// 候选框不弹出、只能用系统默认英文输入，用户被迫频繁切换输入法。
  /// 只在 Windows 调用，其他平台静默返回。
  static Future<void> resetIme() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await channel.invokeMethod<void>('resetIme');
    } catch (_) {
      // 老包原生没有该方法时静默忽略。
    }
  }

  /// 切页轻震：iOS 走原生 UIImpactFeedbackGenerator(.soft)，比 Flutter
  /// 内置 selectionClick（UISelectionFeedbackGenerator）更柔、更短；
  /// 原生不可用时回退内置。抖音/上游同款"轻一下不打扰"的触感。
  static Future<void> softTick() async {
    if (!Haptics.enabled) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await channel.invokeMethod<void>('softTick');
        return;
      } catch (_) {
        // 老包原生没有该方法时静默回退内置反馈。
      }
    }
    await Haptics.tick();
  }

  /// 站点人机验证：iOS 用原生 WKWebView，Windows 拉起本机真实浏览器（Edge/Chrome）
  /// 走一遍 Cloudflare 挑战，成功后返回拿到的 cookie 与真实 UA（cf_clearance 绑 UA）。
  static Future<({String cookie, String userAgent})?> solveChallenge(
    String url,
    String host,
  ) async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return WindowsBrowserChallenge.instance.solve(url, host);
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      final data = await channel
          .invokeMapMethod<String, dynamic>('challenge', {
            'url': url,
            'host': host,
          })
          .timeout(const Duration(minutes: 4));
      final cookie = data?['cookie'];
      if (cookie is! String || cookie.isEmpty) return null;
      final agent = data?['ua'];
      return (
        cookie: cookie,
        userAgent: agent is String ? agent : '',
      );
    } catch (_) {
      return null;
    }
  }

  /// 用验证过的那台浏览器抓页面 HTML（指纹与过验证那次一致）。
  /// 返回原始 HTML；失败返回 null。iOS 走 WKWebView，Windows 走真实浏览器通道。
  static Future<String?> webFetch(String url, String host) async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return WindowsBrowserChallenge.instance.fetch(url, host);
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      // 91porn 的 Cloudflare 托管挑战实测要 18~24 秒才放行，原生侧还要等标题
      // 脱离挑战态再取 HTML；25 秒会在挑战没过时就超时返回 null，缓存里没页面
      // 模块继续 403，表现就是「验证了还要验证」。这里放宽到 60 秒。
      return await channel
          .invokeMethod<String>('webFetch', {'url': url, 'host': host})
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      return null;
    }
  }

  static var _televisionMode = false;
  static var _phoneMode = false;

  static Future<AppDevice> detect({
    AppDevice fallback = const AppDevice(),
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      try {
        final info = await PackageInfo.fromPlatform();
        return AppDevice(version: info.version);
      } catch (_) {
        return fallback;
      }
    }
    try {
      final data = await channel
          .invokeMapMethod<String, dynamic>('deviceInfo')
          .timeout(const Duration(seconds: 2));
      final television = data?['television'];
      if (television is! bool) return fallback;
      final version = data?['version'];
      return AppDevice(
        television: television,
        version: version is String && version.isNotEmpty
            ? version
            : fallback.version,
      );
    } on PlatformException {
      return fallback;
    } on MissingPluginException {
      return fallback;
    } on TimeoutException {
      return fallback;
    }
  }

  static Future<bool> compatibleRendering() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await channel.invokeMethod<bool>('compatibleRendering') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setCompatibleRendering(bool enabled) async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      await channel.invokeMethod('setCompatibleRendering', {
        'enabled': enabled,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setTelevisionMode(bool enabled) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _televisionMode = enabled;
      return setPlayerOrientation(PlayerOrientation.auto);
    }
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await channel.invokeMethod<void>('setTelevisionMode', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  static Future<void> setPhoneMode(bool enabled) {
    _phoneMode = enabled;
    return releaseOrientation();
  }

  static Future<void> releaseOrientation() => setPlayerOrientation(
    _phoneMode ? PlayerOrientation.lockedPortrait : PlayerOrientation.auto,
  );

  static Future<void> setPlayerOrientation(
    PlayerOrientation orientation,
  ) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await channel.invokeMethod<void>('setPlayerOrientation', {
          'mode': orientation.name,
        });
      } catch (_) {}
      return;
    }
    try {
      await SystemChrome.setPreferredOrientations(switch (_televisionMode
          ? PlayerOrientation.landscape
          : orientation) {
        PlayerOrientation.landscape => const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ],
        PlayerOrientation.lockedLandscape => const [
          DeviceOrientation.landscapeRight,
        ],
        PlayerOrientation.portrait || PlayerOrientation.lockedPortrait =>
          const [DeviceOrientation.portraitUp],
        PlayerOrientation.auto => const [],
      });
    } catch (_) {}
  }

  static Future<double?> brightness() async {
    try {
      return await channel.invokeMethod<double>('getBrightness');
    } catch (_) {
      return null;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await channel.invokeMethod<void>('setBrightness', {'brightness': value});
    } catch (_) {}
  }

  static Future<void> resetBrightness() async {
    try {
      await channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double?> volume() async {
    try {
      return await channel.invokeMethod<double>('volume');
    } catch (_) {
      return null;
    }
  }

  static Future<void> setVolume(double value) async {
    try {
      await channel.invokeMethod<void>('setVolume', {'volume': value});
    } catch (_) {}
  }

  static Future<String?> createDocument(String name, String mimeType) async {
    try {
      return await channel.invokeMethod<String>('createDocument', {
        'name': name,
        'mimeType': mimeType,
      });
    } on PlatformException catch (error) {
      throw AppFailure(error.message ?? '无法创建文件');
    }
  }

  static Future<bool> requestVideoExport() async {
    try {
      return await channel.invokeMethod<bool>('requestVideoExport') ?? false;
    } on PlatformException catch (error) {
      throw AppFailure(error.message ?? '无法申请存储权限');
    }
  }

  static Future<void> exportVideo(
    String source,
    String folder,
    String name,
  ) async {
    try {
      await channel.invokeMethod<void>('exportVideo', {
        'source': source,
        'folder': folder,
        'name': name,
      });
    } on PlatformException catch (error) {
      throw AppFailure(error.message ?? '导出失败');
    }
  }

  /// 保存视频到系统相册（iOS）。原生返回非空字符串表示错误信息。
  static Future<void> saveVideoToPhotos(String source) async {
    try {
      final error = await channel.invokeMethod<String?>('saveVideoToPhotos', {
        'source': source,
      });
      if (error != null && error.isNotEmpty) throw AppFailure(error);
    } on PlatformException catch (error) {
      throw AppFailure(error.message ?? '保存到相册失败');
    }
  }

  /// 用系统分享面板打开视频（iOS）：可存储到文件、或用其他支持 mp4 的 App 打开。
  static Future<void> openVideoWith(String source) async {
    try {
      final error = await channel.invokeMethod<String?>('openVideoWith', {
        'source': source,
      });
      if (error != null && error.isNotEmpty) throw AppFailure(error);
    } on PlatformException catch (error) {
      throw AppFailure(error.message ?? '打开分享面板失败');
    }
  }

  static Future<void> deleteDocument(String uri) async {
    try {
      await channel.invokeMethod<bool>('deleteDocument', {'uri': uri});
    } catch (_) {}
  }

  static Future<({int level, bool charging})?> battery() async {
    try {
      final data = await channel.invokeMapMethod<String, dynamic>('battery');
      final level = data?['level'];
      if (level is! int) return null;
      return (level: level, charging: data?['charging'] == true);
    } catch (_) {
      return null;
    }
  }
}

enum PlayerOrientation {
  landscape,
  lockedLandscape,
  portrait,
  lockedPortrait,
  auto,
}
