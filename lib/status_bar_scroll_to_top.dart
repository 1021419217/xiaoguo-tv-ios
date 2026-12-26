import 'package:flutter/material.dart';

/// iOS「单击顶部状态栏回到顶部」。
///
/// Flutter 3.47 的 iOS 引擎已经会把状态栏单击通过官方通道分发给
/// [WidgetsBindingObserver.handleStatusBarTap]，默认的 [Scaffold] 只会回顶
/// 它自己那一层 [PrimaryScrollController]。本应用主壳 Scaffold 下面有多个
/// 独立 Navigator 和独立 ScrollController（首页各分类、详情、作者页、搜索、
/// 下载页等），所以默认实现找不到可回顶的列表，点状态栏就没反应。
///
/// 这里在 MaterialApp 外层监听所有垂直滚动通知，记住用户最近滚动的那个
/// ScrollPosition；收到 handleStatusBarTap 时把它滚回顶部。这样无需逐个页面
/// 改控制器，也只回顶当前正在看的列表，不会影响后台页面。
class StatusBarScrollToTop extends StatefulWidget {
  const StatusBarScrollToTop({super.key, required this.child});

  final Widget child;

  static ScrollPosition? _lastPosition;
  static BuildContext? _lastContext;

  @override
  State<StatusBarScrollToTop> createState() => _StatusBarScrollToTopState();

  static bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final position = notification.metrics;
    if (position is! ScrollPosition) return false;
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification) {
      _lastPosition = position;
      _lastContext = notification.context;
    }
    return false;
  }

  static void scrollToTop() {
    final position = _lastPosition;
    final context = _lastContext;
    if (position == null || context == null || !context.mounted) {
      _lastPosition = null;
      _lastContext = null;
      return;
    }
    if (!position.hasPixels || position.pixels <= position.minScrollExtent) {
      return;
    }
    try {
      position.animateTo(
        position.minScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      _lastPosition = null;
      _lastContext = null;
    }
  }
}

class _StatusBarScrollToTopState extends State<StatusBarScrollToTop>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void handleStatusBarTap() {
    StatusBarScrollToTop.scrollToTop();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: StatusBarScrollToTop._onScroll,
        child: widget.child,
      );
}
