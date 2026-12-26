import 'package:flutter/material.dart';

import 'focus_ring.dart';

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
    return Material(
      color: colors.surfaceContainer.withValues(alpha: 0.72),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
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
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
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
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  /// 圆角方块渐变图标主色；不传时用主题色的低饱和版本。
  final Color? iconColor;

  /// 图标本身颜色；不传时用白色。图标底色偏浅时要传深色，否则白底白图标糊成一片。
  final Color? iconForeground;

  /// 紧凑档：设置主页的分组入口用原小号（标题 15.5 / 副标题 12.5），
  /// 不跟随二级菜单那套放大主题。二级菜单里的条目保持默认 false（大号），
  /// 这样「二级菜单字号统一」和「主页字号不变」可以同时成立。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = iconColor ?? colors.primary.withValues(alpha: 0.85);
    return TileFocus(
      builder: (focusNode) => ListTile(
        focusNode: focusNode,
        // 原来是硬编码 60/72，比 M3 默认还高，一屏放不下几项、看着松散。
        // 收到 48/64：普通行 60→48，带副标题 72→64。
        minTileHeight: subtitle == null ? 48 : 64,
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        horizontalTitleGap: 14,
        // 对齐「有个果」设置页：32×32 圆角 9 渐变方块 + 白色符号。
        leading: icon == null
            ? null
            : Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [base, base.withValues(alpha: 0.76)],
                  ),
                ),
                child: Icon(
                  icon,
                  size: 17,
                  color: iconForeground ?? Colors.white,
                ),
              ),
        // 两档字号：
        // - compact（设置主页分组入口）：沿用原来的 15.5 / 12.5，主页大小不变；
        // - 默认（二级菜单条目）：跟随主题 17 / 14.5，和 SwitchTile 保持同一档，
        //   把二级菜单里偏小的值选择类条目统一到大的一档。
        title: Text(
          title,
          style: compact
              ? TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  color: colors.onSurface,
                )
              : Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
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
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.1,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.95),
                      )
                    : Theme.of(context).textTheme.bodyMedium?.copyWith(
                        height: 1.4,
                        fontWeight: FontWeight.w500,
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
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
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
