import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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
    const duration = Duration(milliseconds: 280);
    const curve = Curves.easeOutCubic;
    // 先命中测试当前屏幕：IndexedStack 里后台 tab 的 ScrollPosition 仍
    // mounted，若直接回顶 _lastPosition，进详情页 / 切 tab 后点状态栏会
    // 把后台首页滚回顶、当前页纹丝不动。只回顶当前可见且已滚动的视口。
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view != null) {
      final size = view.physicalSize / view.devicePixelRatio;
      for (final probe in [
        Offset(size.width / 2, 12),
        size.center(Offset.zero),
        Offset(size.width / 2, size.height * 0.72),
      ]) {
        final result = HitTestResult();
        WidgetsBinding.instance.hitTestInView(result, probe, view.viewId);
        for (final entry in result.path) {
          if (entry.target
              case RenderViewportBase(offset: final ScrollPosition p)
              when p.axis == Axis.vertical &&
                  p.hasContentDimensions &&
                  p.pixels > p.minScrollExtent) {
            p.animateTo(
              p.minScrollExtent,
              duration: duration,
              curve: curve,
            );
            return;
          }
        }
      }
    }
    // 命中测试没找到已滚动视口时，才回退到最近一次滚动记录。
    final position = _lastPosition;
    final context = _lastContext;
    if (position == null || (context != null && !context.mounted)) return;
    try {
      if (position.hasPixels &&
          position.pixels > position.minScrollExtent) {
        position.animateTo(
          position.minScrollExtent,
          duration: duration,
          curve: curve,
        );
      }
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
