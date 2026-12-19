import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../catalog_filter.dart';
import '../../haptics.dart';

/// 搜索页顶栏右侧的圆形筛选按钮（与首页两段式胶囊同款磨砂视觉）。
class CatalogFilterButton extends StatelessWidget {
  const CatalogFilterButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : theme.colorScheme.onSurface;
    return Tooltip(
      message: '排序与筛选',
      child: Semantics(
        button: true,
        label: '排序与筛选',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(19),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              unawaited(Haptics.tick());
              onPressed();
            },
            borderRadius: BorderRadius.circular(19),
            splashColor: ink.withValues(alpha: 0.10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: dark ? 0.09 : 0.06),
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(
                      color: ink.withValues(alpha: dark ? 0.12 : 0.10),
                    ),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: ink.withValues(alpha: 0.92),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 已生效条件 chips 条 + 命中计数（贴在列表上方，未选条件时不占位）。
class CatalogFilterChipsBar extends StatelessWidget {
  const CatalogFilterChipsBar({
    super.key,
    required this.filter,
    required this.rawCount,
    required this.shownCount,
    required this.onChanged,
  });
  final CatalogFilter filter;
  final int rawCount;
  final int shownCount;
  final ValueChanged<CatalogFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    if (!filter.isActive) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final chips = filter.activeChips;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final chip in chips)
                _AppliedChip(
                  label: chip.label,
                  onRemove: () => onChanged(chip.next),
                ),
              TextButton(
                onPressed: () {
                  unawaited(Haptics.tick());
                  onChanged(CatalogFilter.none);
                },
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('重置', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '已加载 $rawCount 条 · 符合 $shownCount 条',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppliedChip extends StatelessWidget {
  const _AppliedChip({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          unawaited(Haptics.tick());
          onRemove();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 5, 6, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.onPrimary,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.close_rounded, size: 13, color: colors.onPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
