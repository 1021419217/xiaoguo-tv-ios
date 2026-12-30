import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog_filter.dart';
import '../../haptics.dart';
import 'dsh_backdrop.dart';
import 'glass_pill_button.dart';

/// 搜索页的 44 圆形 chrome 筛选钮，与返回圆钮同一套材质、同高、同边距。
class CatalogFilterButton extends StatelessWidget {
  const CatalogFilterButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return DshChromeSurface(
      circle: true,
      semanticLabel: '排序与筛选',
      onTap: () {
        unawaited(Haptics.tick());
        onPressed();
      },
      child: Icon(Icons.tune_rounded, size: DshChrome.iconSize, color: ink.withValues(alpha: 0.92)),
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
      padding: const EdgeInsets.only(top: 5, bottom: 4),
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
            '已加载 $rawCount 条 · 符合 $shownCount 条 · 下滑继续筛选',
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
