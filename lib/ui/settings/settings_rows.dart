import 'package:flutter/material.dart';
import '../app_scope.dart';
import '../widgets/elastic_switch.dart';
import '../widgets/focus_ring.dart';
import '../widgets/group_card.dart';
import '../widgets/app_snack_bar.dart';

import '../widgets/bar_button.dart';

import '../widgets/frosted_header.dart';

bool settingsSplit(BuildContext context) =>
    switch (AppScope.formFactorOf(context)) {
      FormFactor.phone => false,
      FormFactor.television => true,
      FormFactor.pad ||
      FormFactor.window => MediaQuery.sizeOf(context).width >= 840,
    };
Future<void> saveSetting(
  BuildContext context,
  Future<void> Function() change,
) => change().catchError((Object failure) {
  if (context.mounted) {
    appToast(context,
        duration: Duration(milliseconds: 1400),
        content: Text('$failure'),
      );
  }
});
/// 三级选项页：iOS 推入式大圆角分组列表，取代原来的原生 SimpleDialog。
/// 选中项用重点色勾选，与一级分类下划线同色系；每行前置 Phosphor duotone 现成图标。
Future<T?> showOptionDialog<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T? selected,
}) {
  final colors = Theme.of(context).colorScheme;
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(
      builder: (pageContext) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          flexibleSpace: const FrostedHeader(fill: true),
          leading: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: BarButton(
              icon: Icons.arrow_back_rounded,
              tooltip: '返回',
              onPressed: () => Navigator.pop(pageContext),
            ),
          ),
          title: GlassTitle(title: title),
        ),
        body: SafeArea(
          top: true,
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              GroupCard(
                children: [
                  for (final (i, option) in options.entries.indexed) ...[
                    if (i > 0) const Divider(indent: 16, endIndent: 16),
                    TileFocus(
                      builder: (focusNode) => ListTile(
                        focusNode: focusNode,
                        contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                        minTileHeight: 46,
                        autofocus: option.key == selected,
                        selected: option.key == selected,
                        title: Text(
                          option.value,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                        trailing: option.key == selected
                            ? Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: colors.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(pageContext, option.key),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 设置页分组卡片固定底色：深色下不随海报氛围色透出，
/// 让每一组图标底座（统一的深灰蓝圆 PNG）落在完全一致的底色上，
/// 避免出现某组卡片发白/发黑、图标底座观感不一致。
Color? settingsCardTint(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF27242B)
        : null;

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => GroupCard(
    tint: settingsCardTint(context),
    children: [
      for (final (index, child) in children.indexed) ...[
        if (index > 0) const Divider(indent: 16, endIndent: 16),
        child,
      ],
    ],
  );
}
class SwitchTile extends StatelessWidget {
  const SwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => TileFocus(
    builder: (focusNode) => ListTile(
      focusNode: focusNode,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      // 显式走主题字号，和 SettingsTile 保持同一档大小（标题 17 / 副标题 14.5）。
      title: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.35,
                fontWeight: FontWeight.w400,
                letterSpacing: -0.1),
            ),
      // DawnUI Elastic Switch：两条边两根弹簧，先拉长越过轨道再收拢。
      trailing: ElasticSwitch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    ),
  );
}
class ValueTile<T> extends StatelessWidget {
  const ValueTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String? subtitle;
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  Future<void> _choose(BuildContext context) async {
    final selection = await showOptionDialog<T>(
      context,
      title: title,
      options: options,
      selected: value,
    );
    if (selection != null && selection != value) onChanged?.call(selection);
  }
  @override
  Widget build(BuildContext context) {
    final label = options[value];
    final enabled = onChanged != null;
    final onTap = enabled ? () => _choose(context) : null;
    if (!settingsSplit(context)) {
      return SettingsTile(
        title: title,
        subtitle: subtitle,
        value: label,
        enabled: enabled,
        onTap: onTap,
      );
    }
    final colors = Theme.of(context).colorScheme;
    return SettingsTile(
      title: title,
      subtitle: subtitle,
      enabled: enabled,
      onTap: onTap,
      trailing: label == null
          ? null
          : Container(
              height: 40,
              padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
              decoration: BoxDecoration(
                border: Border.all(
                  color: enabled ? colors.outline : colors.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: enabled
                          ? colors.onSurface
                          : colors.onSurface.withValues(alpha: 0.38)),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: enabled
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: 0.38),
                  ),
                ],
              ),
            ),
    );
  }
}
