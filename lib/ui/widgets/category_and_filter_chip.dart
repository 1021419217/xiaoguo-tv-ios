import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../haptics.dart';

/// 分类栏右端的两段式胶囊「分类 │ ⚙」。
///
/// 外框沿用旧「全部分类」胶囊的全部规格：高 38、圆角 19、图标 16、低对比
/// 磨砂。只把文字从「全部分类」缩成「分类」并在右半格 32px 放进筛选
/// 图标，总宽约 96.6px 与顶栏搜索胶囊等宽，右留白 16 与搜索胶囊右缘对齐。
/// 点击区：两半各自撑满 38px 整高、splash/highlight 全透明——去掉点击时
/// 浮出的灰色矩形（旧 splashColor），也去掉 Tooltip 长按与点击的手势竞争，
/// 解决「点下去有阴影、有时点不到」。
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
    return Builder(
      builder: (anchor) => Padding(
        padding: const EdgeInsets.only(left: 8, right: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 1,
              height: 22,
              color: ink.withValues(alpha: dark ? 0.14 : 0.10),
            ),
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: dark ? 0.09 : 0.06),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: ink.withValues(alpha: dark ? 0.12 : 0.10),
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          button: true,
                          label: '全部分类',
                          child: InkWell(
                            onTap: () {
                              unawaited(Haptics.tick());
                              onShowAll(anchor);
                            },
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            hoverColor: Colors.transparent,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 10,
                                right: 6,
                              ),
                              child: SizedBox(
                                height: 38,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.grid_view_rounded,
                                      size: 16,
                                      color: ink.withValues(alpha: 0.92),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '分类',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -0.2,
                                        color: ink.withValues(alpha: 0.92),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 22,
                          color: ink.withValues(alpha: dark ? 0.14 : 0.10),
                        ),
                        Semantics(
                          button: true,
                          label: '排序与筛选',
                          child: SizedBox(
                            width: 32,
                            height: 38,
                            child: InkWell(
                              onTap: () {
                                unawaited(Haptics.tick());
                                onOpenFilter();
                              },
                              splashColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              hoverColor: Colors.transparent,
                              child: Center(
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 16,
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}
