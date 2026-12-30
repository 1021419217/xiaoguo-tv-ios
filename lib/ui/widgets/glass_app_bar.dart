import 'package:flutter/material.dart';

import 'bar_button.dart';
import 'frosted_header.dart';

/// 统一磨砂顶栏：内容从背后透出、与底栏同一套玻璃语言。
/// 标题为干净纯文字（不套玻璃胶囊壳）；默认返回钮为 44 圆形玻璃返回钮（左距 16）。
AppBar glassAppBar({
  String? title,
  Widget? titleWidget,
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double? toolbarHeight,
  double? titleSpacing,
  bool automaticallyImplyLeading = true,
  bool centerTitle = false,
}) {
  Widget? resolvedLeading = leading;
  if (resolvedLeading == null && automaticallyImplyLeading) {
    resolvedLeading = Builder(
      builder: (context) {
        if (!Navigator.of(context).canPop()) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(left: 12),
          child: BarButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        );
      },
    );
  }
  return AppBar(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    flexibleSpace: const FrostedHeader(fill: true),
    automaticallyImplyLeading: false,
    titleSpacing: titleSpacing,
    centerTitle: centerTitle,
    leading: resolvedLeading,
    bottom: bottom,
    toolbarHeight: toolbarHeight,
    title: titleWidget ??
        (title == null
            ? null
            : Builder(
                builder: (ctx) => Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurface,
                    ),
                  ),
                ),
              )),
    actions: actions,
  );
}
