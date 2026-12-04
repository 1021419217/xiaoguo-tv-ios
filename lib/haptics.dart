import 'package:flutter/services.dart';

/// 触觉反馈入口，分两条互不干扰的通道。
///
/// 普通反馈（切页、点按等）走 [tick] / [impact]，由设置页「全局震动」
/// 的 [enabled] 控制，默认值 true，启动时由 LocalStore 的持久化值覆盖。
///
/// 播放器手势反馈走 [playerTick] / [playerImpact]，**不受全局震动开关
/// 影响**，只由调用方按播放器自己的「滑动快进震动」偏好决定是否触发。
/// 这样全局关掉震动后，播放器手势仍可由播放器里的独立开关单独控制。
class Haptics {
  Haptics._();

  static bool enabled = true;

  /// 轻震（选 tab、点按等绝大多数场景）。
  static Future<void> tick() async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  /// 中等震动（明确操作）。
  static Future<void> impact() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }

  /// 播放器手势轻震（横滑刻度、双击快进、捏合等）。
  /// [hapticOn] 直接传播放偏好里的 swipeSeekHaptic，绕过全局开关。
  static Future<void> playerTick(bool hapticOn) async {
    if (!hapticOn) return;
    await HapticFeedback.selectionClick();
  }

  /// 播放器手势中震（长按倍速等）。
  static Future<void> playerImpact(bool hapticOn) async {
    if (!hapticOn) return;
    await HapticFeedback.mediumImpact();
  }
}
