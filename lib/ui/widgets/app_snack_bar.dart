import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'toast_stack.dart';

/// 提示条铁律（2026-12-19 用户明确要求 / 2026-12-30 升级为通知堆叠）：
/// 全 App 的提示一律走本文件的 [appToast]，按文案实际宽度收窄成悬浮胶囊，
/// 由 [ToastStack] 在**底部中央**、浮在底部玻璃胶囊之上栈式弹出（DawnUI · Toast Stack 的
/// 底部镜像：新通知从下方升起，旧通知往上退 translateY(-i*9) scale(1-i*.08) opacity 1-i*.3）。
/// 顶部会压到站源/搜索/分类条等常驻控件，2027-01-01 刘总明确否掉顶部落点。
/// **禁止再直接写 `ScaffoldMessenger...showSnackBar(...)` / `SnackBar(...)`**——
/// 一是旧的 SnackBar 同时只显示一条、新的会把旧的顶掉；二是 floating 主题不设 width
/// 时会撑满整行（屏宽 − 32），短文案两侧留下大片黑底留白，非常难看。
/// 已写入 docs/VERIFY.md。
///
/// 用法：
/// ```dart
/// appToast(context, content: Text('已复制'), duration: ...);
/// ```
/// 自定义 content（如带图标/按钮的 Row）时，用 [measureText] 传用于测宽的纯文案、
/// [extraWidth] 补图标/按钮宽度。
void appToast(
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

  // 提示条内容左右内边距各 16，再各留 8 的余量，文字正好不换行。
  var fitted = (textWidth > 0 ? textWidth : 160) + 48 + extraWidth;
  if (action != null) {
    // 动作按钮（如「撤销」）：文字宽 + 按钮内边距 + 与正文间距 + 两侧动作边距。
    fitted += measure(action.label, theme.textTheme.labelLarge ?? style) + 64;
  }

  final maxWidth = MediaQuery.sizeOf(context).width - 32;
  final minWidth = math.min(96.0, maxWidth);
  var width = fitted < minWidth
      ? minWidth
      : (fitted > maxWidth ? maxWidth : fitted);
  width = width.ceilToDouble();
  if (width > maxWidth) width = maxWidth;

  ToastStack.instance.show(
    context,
    ToastData(
      width: width,
      content: content,
      action: action,
      duration: duration ?? const Duration(milliseconds: 4000),
      persist: persist ?? false,
    ),
  );
}

/// 收起当前所有提示（原 `messenger.hideCurrentSnackBar()` 的对应物）。
void dismissAppToasts() => ToastStack.instance.dismissAll();
