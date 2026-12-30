import 'dart:async';

import 'package:flutter/material.dart';

import '../../haptics.dart';

/// 分类栏右端的两段式胶囊「分类 │ ⚙」。
///
/// 照搬 dsh-Go `CapsuleChoiceChip` / `GlassChip`：44 高、StadiumBorder、
/// 白 7% 底、无描边、零模糊、无内部分割线，靠间距与 600 字重分组。
/// 两半各自撑满 44 整高、splash/highlight 全透明，避免灰矩形与手势竞争。
class CategoryAndFilterChip extends StatelessWidget {
  const CategoryAndFilterChip({
    super.key,
    required this.onShowAll,
    required this.onOpenFilter,
  });
  final void Function(BuildContext anchor) onShowAll;
  final VoidCallback onOpenFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : theme.colorScheme.onSurface;
    final fill = dark
        ? Colors.white.withValues(alpha: 0.07)
        : theme.colorScheme.onSurface.withValues(alpha: 0.05);
    return Builder(
      builder: (anchor) => Padding(
        padding: const EdgeInsets.only(left: 8, right: 16),
        child: Container(
          height: 44,
          decoration: ShapeDecoration(
            color: fill,
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: true,
                label: '全部分类',
                child: Material(
                  color: Colors.transparent,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    onTap: () {
                      unawaited(Haptics.tick());
                      onShowAll(anchor);
                    },
                    customBorder: const StadiumBorder(),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                      child: SizedBox(
                        height: 44,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 7,
                          children: [
                            Icon(
                              Icons.grid_view_rounded,
                              size: 20,
                              color: ink.withValues(alpha: 0.92),
                            ),
                            Text(
                              '分类',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ink.withValues(alpha: 0.92),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: '排序与筛选',
                child: Material(
                  color: Colors.transparent,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    onTap: () {
                      unawaited(Haptics.tick());
                      onOpenFilter();
                    },
                    customBorder: const StadiumBorder(),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.tune_rounded,
                        size: 20,
                        color: ink.withValues(alpha: 0.92),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
