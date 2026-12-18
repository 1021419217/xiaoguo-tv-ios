import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 提示条铁律（2026-12-19 用户明确要求）：
/// 全 App 的底部提示一律走本文件的 [appSnackBar]，按文案实际宽度收窄成悬浮胶囊；
/// **禁止再直接写 `SnackBar(...)`**——全局 floating 主题不设 width 时会撑满整行
/// （屏宽 − 32），短文案两侧留下大片黑底留白，非常难看。
/// 已写入 docs/VERIFY.md，并由 audit_feature_loss.mjs 全仓扫描兜底。
///
/// 用法：
/// ```dart
/// ScaffoldMessenger.of(context).showSnackBar(
///   appSnackBar(context, content: Text('已复制'), duration: ...),
/// );
/// ```
/// 自定义 content（如带图标/按钮的 Row）时，用 [measureText] 传用于测宽的纯文案、
/// [extraWidth] 补图标/按钮宽度。
SnackBar appSnackBar(
  BuildContext context, {
  required Widget content,
  Duration? duration,
  SnackBarAction? action,
  bool? persist,
  String? measureText,
  TextStyle? measureStyle,
  double extraWidth = 0,
}) {
  final theme = Theme.of(context);
  final baseStyle =
      theme.snackBarTheme.contentTextStyle ??
      theme.textTheme.bodyMedium ??
      const TextStyle(fontSize: 14);
  final scaler = MediaQuery.textScalerOf(context);

  double measure(String value, TextStyle style) {
    if (value.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  var text = measureText ?? '';
  var style = measureStyle ?? baseStyle;
  if (content is Text) {
    if (text.isEmpty) {
      text = content.data ?? content.textSpan?.toPlainText() ?? '';
    }
    if (measureStyle == null && content.style != null) {
      style = baseStyle.merge(content.style);
    }
  }
  final textWidth = measure(text, style);

  // floating SnackBar 内容左右内边距各 16，再各留 8 的余量，文字正好不换行。
  var fitted = (textWidth > 0 ? textWidth : 160) + 48 + extraWidth;
  if (action != null) {
    // 动作按钮（如「撤销」）：文字宽 + TextButton 内边距 + 与正文间距 + 两侧动作边距。
    fitted += measure(action.label, theme.textTheme.labelLarge ?? style) + 64;
  }

  final maxWidth = MediaQuery.sizeOf(context).width - 32;
  final minWidth = math.min(96.0, maxWidth);
  var width = fitted < minWidth
      ? minWidth
      : (fitted > maxWidth ? maxWidth : fitted);
  width = width.ceilToDouble();
  if (width > maxWidth) width = maxWidth;

  return SnackBar(
    width: width,
    // SnackBar.duration 是非空参数（默认 4 秒），可空的入参在这里回退到默认值。
    duration: duration ?? const Duration(milliseconds: 4000),
    content: content,
    action: action,
    persist: persist,
    // 带动作按钮时宽度贴合文案，保持按钮与文字同一行（不折到第二行）。
    actionOverflowThreshold: action == null ? null : 1.0,
  );
}
