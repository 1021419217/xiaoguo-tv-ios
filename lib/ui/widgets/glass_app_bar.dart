import 'package:flutter/material.dart';

import 'bar_button.dart';
import 'frosted_header.dart';

/// dsh-Go 风格的统一顶栏：没有整条磨砂底板，只有羽化顶罩 + 左上角浮动的
/// 44 圆形 chrome 返回钮（与右上角操作钮同一套材质、四周等距）。
///
/// 配合 `Scaffold(extendBodyBehindAppBar: true)` 使用；此时 `SafeArea(top: true)`
/// 会自动让出「状态栏 + kToolbarHeight」，正文大标题顶部只需再留 6pt（dsh-Go AppPage），
/// 切勿再叠 `kToolbarHeight` 造成顶部大片空白。
AppBar glassAppBar({
  String? title,
  Widget? titleWidget,
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double? toolbarHeight,
  double? titleSpacing,
  bool automaticallyImplyLeading = true,
}) {
  final resolvedLeading = leading ??
      (automaticallyImplyLeading
          ? Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Navigator.of(context).canPop()
                    ? BarButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: '返回',
                        onPressed: () => Navigator.of(context).maybePop(),
                      )
                    : const SizedBox(width: 44),
              ),
            )
          : null);
  return AppBar(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    flexibleSpace: const FrostedHeader(fill: true),
    automaticallyImplyLeading: false,
    titleSpacing: titleSpacing ?? 16,
    leading: resolvedLeading,
    bottom: bottom,
    toolbarHeight: toolbarHeight,
    title: titleWidget ?? (title == null ? null : GlassTitle(title: title)),
    actions: actions,
  );
}
