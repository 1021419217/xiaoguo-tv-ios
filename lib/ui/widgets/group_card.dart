import 'package:flutter/material.dart';

import 'focus_ring.dart';
import 'glass_card.dart';
import 'settings_hub_icon.dart';
import 'settings_sub_icon.dart';

/// 深灰分组圆角卡：项目之间用极细分隔线，卡片带半透明磨砂底色与细描边。
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 用 Material 承载底色而不是 Container：ListTile / InkWell 的水波纹只会画在
    // 最近的 Material 上，套一层带底色的 Container 会把水波纹盖在下面——
    // 设置页所有条目点下去都没有任何反馈，就是这个原因。
    return GlassCard(
      radius: 18,
      child: Material(
        type: MaterialType.transparency,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: colors.outlineVariant),
              ),
            children[i],
          ],
        ],
        ),
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.glyph,
    this.value,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.iconColor,
    this.iconForeground,
    this.compact = false,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  /// 真实 SF Symbols 实心符号；不传时按 icon 兜底映射。
  final SettingsHubGlyph? glyph;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  /// 圆角方块渐变图标配色；不传时用主题强调色渐变。
  final SettingsHubTint? iconColor;

  /// 图标本身颜色；不传时用白色。图标底色偏浅时要传深色，否则白底白图标糊成一片。
  final Color? iconForeground;

  /// 紧凑档：设置主页的分组入口用原小号（标题 15.5 / 副标题 12.5），
  /// 不跟随二级菜单那套放大主题。二级菜单里的条目保持默认 false（大号），
  /// 这样「二级菜单字号统一」和「主页字号不变」可以同时成立。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TileFocus(
      builder: (focusNode) => ListTile(
        focusNode: focusNode,
        // 原来是硬编码 60/72，比 M3 默认还高，一屏放不下几项、看着松散。
        // 收到 48/64：普通行 60→48，带副标题 72→64。
        // 对齐「有个果」SettingsHubRow 的紧凑行距与 12pt 图标-文字间距。
        minTileHeight: compact
            ? (subtitle == null ? 44 : 56)
            : (subtitle == null ? 46 : 56),
        contentPadding: compact
            ? const EdgeInsets.fromLTRB(16, 3, 12, 3)
            : const EdgeInsets.fromLTRB(16, 4, 12, 4),
        horizontalTitleGap: compact ? 12 : 14,
        // 对齐「有个果」SettingsHubRow：30×30 圆角 8 垂直渐变 + 白色实心符号。
        leading: icon == null
            ? settingsSubIcon(context, title)
            : SettingsHubIcon(
                icon: icon,
                glyph: glyph,
                tint: iconColor ?? SettingsHubTint.warm,
                foreground: iconForeground ?? Colors.white,
              ),
        // 两档字号：
        // - compact（设置主页分组入口）：对齐有个果 16 / 12.5、w600 / w400；
        // - 默认（二级菜单条目）：跟随主题 17 / 14.5，和 SwitchTile 保持同一档，
        //   把二级菜单里偏小的值选择类条目统一到大的一档。
        title: Text(
          title,
          style: compact
              ? TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: colors.onSurface,
                )
              : Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: colors.onSurface,
                ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: compact
                    ? TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -0.1,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.95),
                      )
                    : Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -0.1,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.95),
                      ),
              ),
        trailing:
            trailing ??
            (value == null && onTap == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      if (value case final text?)
                        Text(
                          text,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                      if (onTap != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                    ],
                  )),
        onTap: onTap,
        enabled: enabled,
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 8, 0),
    this.compact = false,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  /// 二级页段标题：比一级小一号，保持层级递降。
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: compact
        ? const EdgeInsets.fromLTRB(8, 6, 8, 2)
        : padding,
    child: SizedBox(
      height: compact ? 26 : 40,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: compact ? 14 : 18,
                  fontWeight: compact ? FontWeight.w700 : FontWeight.w800,
                ),
              ),
            ),
          ),
          if (action != null)
            FocusRing(
              radius: 999,
              child: TextButton(onPressed: onAction, child: Text(action!)),
            ),
        ],
      ),
    ),
  );
}
