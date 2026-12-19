import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog_filter.dart';
import '../../haptics.dart';
import '../theme/motion.dart';

/// 底部半屏「排序与筛选」面板。
///
/// 与 ChoicePanel 同款弹层参数（圆角/上滑/640 上限/拖动条），视觉沿用
/// App 的深色中性色：选中 chip = 主色反白，未选 = surfaceContainerHigh。
/// 面板内点选只是暂存，点底部「查看 N 条结果」才应用并返回新条件；
/// 下滑关闭或点遮罩不应用（返回 null）。
Future<CatalogFilter?> showCatalogFilterSheet({
  required BuildContext context,
  required CatalogFilter initial,
  required bool viewsAvailable,
  required int Function(CatalogFilter filter) countOf,
}) {
  return showModalBottomSheet<CatalogFilter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxHeight: 640),
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    builder: (_) => _CatalogFilterSheet(
      initial: initial,
      viewsAvailable: viewsAvailable,
      countOf: countOf,
    ),
  );
}

class _CatalogFilterSheet extends StatefulWidget {
  const _CatalogFilterSheet({
    required this.initial,
    required this.viewsAvailable,
    required this.countOf,
  });
  final CatalogFilter initial;
  final bool viewsAvailable;
  final int Function(CatalogFilter filter) countOf;

  @override
  State<_CatalogFilterSheet> createState() => _CatalogFilterSheetState();
}

class _CatalogFilterSheetState extends State<_CatalogFilterSheet> {
  late CatalogFilter _draft = widget.viewsAvailable
      ? widget.initial
      : widget.initial.copyWith(views: ViewsWindow.all);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = widget.countOf(_draft);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '排序与筛选',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    unawaited(Haptics.tick());
                    setState(() => _draft = CatalogFilter.none);
                  },
                  child: const Text('重置'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '仅筛选已加载内容 · 当前符合 $count 条 · 下滑继续筛选',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel('排序'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in CatalogSort.values)
                          _FilterChip(
                            label: item.label,
                            selected: _draft.sort == item,
                            onTap: () => setState(
                              () => _draft = _draft.copyWith(sort: item),
                            ),
                          ),
                      ],
                    ),
                    const _SectionLabel('发布时间'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in DateWindow.values)
                          _FilterChip(
                            label: item.label,
                            selected: _draft.date == item,
                            onTap: () => setState(
                              () => _draft = _draft.copyWith(date: item),
                            ),
                          ),
                      ],
                    ),
                    const _SectionLabel('视频长度'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in DurationWindow.values)
                          _FilterChip(
                            label: item.label,
                            selected: _draft.duration == item,
                            onTap: () => setState(
                              () => _draft = _draft.copyWith(duration: item),
                            ),
                          ),
                      ],
                    ),
                    _SectionLabel(
                      '播放量',
                      trailing: widget.viewsAvailable ? null : '当前站源无此项',
                    ),
                    Opacity(
                      opacity: widget.viewsAvailable ? 1 : 0.4,
                      child: IgnorePointer(
                        ignoring: !widget.viewsAvailable,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in ViewsWindow.values)
                              _FilterChip(
                                label: item.label,
                                selected: _draft.views == item,
                                onTap: () => setState(
                                  () => _draft = _draft.copyWith(views: item),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: () {
                  unawaited(Haptics.impact());
                  Navigator.pop(context, _draft);
                },
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text('应用筛选 · 已加载中符合 $count 条'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        onTap: () {
          unawaited(Haptics.tick());
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Motion.standard,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          // 不能用 alignment: Alignment.center——Container 一旦设了 alignment
          // 又没固定宽度，就会在 Wrap 里撑满整行，变成通栏大按钮（B 版要求
          // 按内容收缩的小胶囊）。改用 mainAxisSize.min 的 Row 让宽度按文字
          // 收缩、文字垂直居中。
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: 0.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? colors.onPrimary : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
