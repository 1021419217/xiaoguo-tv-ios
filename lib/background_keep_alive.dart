import 'dart:async';

import 'package:flutter/services.dart';

import 'diary_service.dart';

/// 后台保活（下载 + 视频播放共用）。
///
/// iOS 把 App 切到后台几秒后就会挂起整个进程：Go 下载线程停、Flutter 引擎
/// 也被冻结。回到前台时引擎要几秒恢复，期间画面纹理和播放进度流都不更新
/// （音频通道恢复快，所以表现为「只有声音、画面和进度条卡几秒后同步恢复」）。
/// 唯一能长期维持进程活跃的办法是持有一条正在播放的音频通道（Info.plist
/// 已开 audio 后台模式），原生侧循环播放一段静音音频。
///
/// 多个来源各自申请/释放，内部按引用计数：任一来源还需要就保持开启，全部
/// 释放才关。这样下载结束时不会把「播放切后台」的保活误关，反之亦然。
/// 原生失败时会把原因回传，清空申请集以便下次重新尝试（不再静默吞掉）。
class BackgroundKeepAlive {
  BackgroundKeepAlive._();

  static const _channel = MethodChannel('duanju/device');
  static const _downloadKey = 'download';
  static const _playbackKey = 'playback';
  static final Set<String> _reasons = <String>{};
  static String _lastError = '';
  static DateTime? _lastErrorAt;

  /// 下载是否有任务在跑（保留原接口，映射到 download 来源）。
  static void sync(bool needed) => _set(_downloadKey, needed);

  /// 视频播放页切到后台申请保活、回到前台释放。
  static void syncPlayback(bool needed) => _set(_playbackKey, needed);

  static void _set(String key, bool needed) {
    final hadAny = _reasons.isNotEmpty;
    if (needed) {
      _reasons.add(key);
    } else {
      _reasons.remove(key);
    }
    final hasAny = _reasons.isNotEmpty;
    // 无 -> 有：开；有 -> 无：关；其余（某来源增减但仍有其他来源）不动。
    if (!hadAny && hasAny) {
      _apply(true);
    } else if (hadAny && !hasAny) {
      _apply(false);
    }
  }

  static Future<void> _apply(bool needed) async {
    try {
      final result = await _channel
          .invokeMapMethod<String, dynamic>('backgroundKeepAlive', needed);
      final ok = result?['ok'] == true;
      if (ok) {
        DiaryService.add(
          '[保活] ${needed ? '开启' : '关闭'}（来源：${_reasons.join('、')}）',
        );
        return;
      }
      _reasons.clear(); // 失败：允许下次重新申请，不能永久卡在失败状态
      _report(needed, '${result?['error'] ?? '未知原因'}');
    } catch (error) {
      _reasons.clear();
      _report(needed, '$error');
    }
  }

  /// 失败日志按「同一条原因 30 秒内只记一次」来写，别把日记刷爆。
  static void _report(bool needed, String reason) {
    final now = DateTime.now();
    final repeated = reason == _lastError &&
        _lastErrorAt != null &&
        now.difference(_lastErrorAt!) < const Duration(seconds: 30);
    _lastError = reason;
    _lastErrorAt = now;
    if (repeated) return;
    DiaryService.add('[保活] ${needed ? '开启' : '关闭'}失败：$reason');
  }
}
