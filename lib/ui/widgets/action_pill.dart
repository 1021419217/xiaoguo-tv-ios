import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'focus_ring.dart';

/// 「有新版可升」用的薄荷绿。
///
/// 刻意不跟随种子色：界面本来就是「近黑灰阶 + 中性白高光」，
/// 彩色只承担语义（红=破坏性）。用这条低饱和绿既能在深底上读清，
/// 又不会和用户的 6 种主题色（橙/玫红/琥珀/青绿/海蓝/蓝紫）撞架。
const _infoGreen = Color(0xFF34D399);

/// 安装色：紫。和「更新」的薄荷绿同一套通透做法（淡底 + 描边 + 有色字），
/// 只是换成紫——既不跟毛玻璃界面打架，又能和更新/重装一眼区分。
///
/// 底和描边用标准紫；字色用提亮版，保证在近黑底上读得清。
const _installViolet = Color(0xFF7C6BFF);
const _installVioletInk = Color(0xFFB5A9FF);

enum ActionTone {
  /// 普通操作：低对比玻璃胶囊。
  neutral,

  /// 主操作：反色强调（深色主题下为白底黑字）。顶栏「完成/编辑」在用。
  accent,

  /// 安装：淡紫底 + 紫描边 + 亮紫字（和更新按钮同一套通透做法）。
  /// 和「重装」灰幽灵、「更新」薄荷绿三者一眼可分。
  install,

  /// 有新版可升：薄荷绿描边 + 淡绿底，和「安装」「重装」一眼区分开。
  info,

  /// 破坏性操作：只降饱和度的红描边，不铺整块红底。
  danger,
}

/// 全应用统一的操作胶囊：顶栏的「编辑 / 清空 / 全选 / 完成」、模块卡片的
/// 「导出 / 更新 / 卸载」、列表里的「清除已结束」都用它。
///
/// 一套尺寸（34 高、13 号字、6 号图标间距）、一套圆角（999）、一套五种色调，
/// 按钮挨着按钮时视觉重量一致，不会出现 Material 默认字按钮夹在玻璃胶囊中间
/// 那种风格割裂。五种色调分工：neutral=普通、accent=顶栏主操作、install=安装、
/// info=有新版可升、danger=破坏性。
class ActionPill extends StatelessWidget {
  const ActionPill({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.tone = ActionTone.neutral,
    this.height = 42,
    this.fontSize = 14,
    this.focusNode,
    this.autofocus = false,
    this.expanded = false,
    this.frosted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final ActionTone tone;
  final double height;
  final double fontSize;
  final FocusNode? focusNode;
  final bool autofocus;

  /// 撑满可用宽度（用于底部操作条里平分两枚按钮）。
  final bool expanded;

  /// 毛玻璃。参数对齐首页搜索胶囊（sigma 16 + 对角渐变 + 细描边），
  /// 只在背后有东西可透的地方开（模块卡片底色是 0.72 半透明）。
  final bool frosted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : colors.onSurface;
    final active = onPressed != null;
    final (background, border, foreground) = switch (tone) {
      ActionTone.accent => (
        ink.withValues(alpha: active ? 0.92 : 0.16),
        Colors.transparent,
        dark ? const Color(0xFF111114) : colors.surface,
      ),
      ActionTone.install => (
        // 和更新按钮完全同一套通透做法：淡底 + 描边 + 有色字。
        // 紫 vs 绿 vs 灰，三枚并排一眼分清，又都融入毛玻璃界面。
        _installViolet.withValues(alpha: active ? 0.16 : 0.06),
        _installViolet.withValues(alpha: active ? 0.55 : 0.20),
        _installVioletInk.withValues(alpha: active ? 1 : 0.62),
      ),
      ActionTone.info => (
        _infoGreen.withValues(alpha: active ? 0.14 : 0.05),
        _infoGreen.withValues(alpha: active ? 0.38 : 0.12),
        _infoGreen.withValues(alpha: active ? 1 : 0.42),
      ),
      ActionTone.danger => (
        colors.error.withValues(alpha: active ? 0.10 : 0.04),
        colors.error.withValues(alpha: active ? 0.32 : 0.12),
        colors.error.withValues(alpha: active ? 0.92 : 0.36),
      ),
      ActionTone.neutral => (
        ink.withValues(alpha: active ? 0.10 : 0.04),
        ink.withValues(alpha: active ? 0.16 : 0.08),
        ink.withValues(alpha: active ? 0.92 : 0.30),
      ),
    };
    // 毛玻璃模式下：底色交给渐变 + BackdropFilter，Material 只负责水波纹。
    // 安装和更新用同样的通透浓度（0.26），重装维持更淡的灰玻璃（0.15）。
    final frostedTop = switch (tone) {
      ActionTone.install => 0.26,
      ActionTone.info => 0.26,
      _ => 0.15,
    };
    // 安装是淡紫底，用提亮的紫字（foreground）；重装灰玻璃用中性色。
    final inkColor = foreground;

    final body = SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            Icon(icon, size: 16, color: inkColor),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: inkColor,
              ),
            ),
          ],
        ),
      ),
    );

    Widget surface = Material(
      color: frosted ? Colors.transparent : background,
      shape: frosted ? const StadiumBorder() : StadiumBorder(side: BorderSide(color: border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        focusNode: focusNode,
        autofocus: autofocus,
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: body,
      ),
    );

    if (frosted) {
      surface = ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  background.withValues(alpha: active ? frostedTop : frostedTop * 0.5),
                  background.withValues(alpha: active ? frostedTop * 0.38 : frostedTop * 0.20),
                ],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border),
            ),
            child: surface,
          ),
        ),
      );
    }

    return FocusRing(radius: 999, child: surface);
  }
}

enum TextPillTone {
  /// 中性灰玻璃（全选）。
  neutral,

  /// 主操作：深色下白底黑字，和顶栏「完成」、全局 FilledButton 同一套。
  ///
  /// 刻意不用种子色 / error 色：界面是近黑灰阶 + 中性白高光，
  /// 之前用 error（橙种子下呈橙粉）铺整块主按钮，和整体玻璃风格割裂。
  accent,

  /// 弱化操作（清空）：比中性更淡的灰，不靠颜色抢戏。
  quiet,

  /// 纯文字（无底色）：底部居中小簇里的「全选 / 清空」用，只靠明暗区分。
  plain,
}

/// 纯文字胶囊：追剧/历史/下载管理态的「管理 / 完成 / 全选 / 删除所选 / 清空」。
/// 不带图标，位置和权重都让给文字本身；配色走中性玻璃，和整体界面统一。
class TextActionPill extends StatelessWidget {
  const TextActionPill({
    super.key,
    required this.label,
    this.onPressed,
    this.tone = TextPillTone.neutral,
    this.height = 40,
    this.expanded = false,
    this.fontSize = 14,
  });

  final String label;
  final VoidCallback? onPressed;
  final TextPillTone tone;
  final double height;
  final bool expanded;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = theme.brightness == Brightness.dark
        ? Colors.white
        : colors.onSurface;
    final active = onPressed != null;
    final (background, foreground) = switch (tone) {
      TextPillTone.neutral => (
        ink.withValues(alpha: active ? 0.12 : 0.06),
        ink.withValues(alpha: active ? 1 : 0.42),
      ),
      TextPillTone.accent => (
        ink.withValues(alpha: active ? 0.92 : 0.30),
        theme.brightness == Brightness.dark
            ? const Color(0xFF111114)
            : colors.surface,
      ),
      TextPillTone.quiet => (
        ink.withValues(alpha: active ? 0.06 : 0.03),
        ink.withValues(alpha: active ? 0.62 : 0.30),
      ),
      TextPillTone.plain => (
        // 底栏是悬浮在剧照上的：必须自带一层底，否则纯字压在亮色封面上
        // 完全读不出来（实机反馈「看不清全选跟清空」）。用近黑玻璃底
        // 而不是纯透明，既保证可读，又不会像实心块那样抢戏。
        (theme.brightness == Brightness.dark
                ? const Color(0xFF111116)
                : Colors.white)
            .withValues(alpha: active ? 0.82 : 0.58),
        ink.withValues(alpha: active ? 0.95 : 0.45),
      ),
    };
    // plain 需要一层细描边把它从背景里「托」出来，其余色调不需要。
    final border = tone == TextPillTone.plain
        ? BorderSide(
            color: ink.withValues(alpha: active ? 0.20 : 0.12),
          )
        : BorderSide.none;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(21),
      side: border,
    );
    final surface = Material(
      color: background,
      clipBehavior: Clip.antiAlias,
      shape: shape,
      child: InkWell(
        onTap: onPressed,
        customBorder: shape,
        child: SizedBox(
          height: height,
          width: expanded ? double.infinity : null,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 8 : 14,
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return FocusRing(radius: 21, child: surface);
  }
}
