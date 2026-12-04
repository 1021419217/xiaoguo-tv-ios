import 'package:flutter/services.dart';

/// 全局震动开关。
///
/// App 内所有触觉反馈都经过这里，设置页的「全局震动」开关通过
/// [Haptics.enabled] 统一控制；关闭后任何入口都不再震动。
/// 默认值 true，启动时由 App 用 LocalStore 的持久化值覆盖。
class Haptics {
  Haptics._();

  static bool enabled = true;

  /// 轻震（选 tab、点按、滑动刻度等绝大多数场景）。
  static Future<void> tick() async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }

  /// 中等震动（双击快进/快进切换等明确操作）。
  static Future<void> impact() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }
}
