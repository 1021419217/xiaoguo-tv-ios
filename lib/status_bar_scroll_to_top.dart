import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// iOS「单击顶部状态栏回到顶部」。
///
/// Flutter 3.47 的 iOS 引擎会把状态栏单击通过
/// [WidgetsBindingObserver.handleStatusBarTap] 分发给所有 observer；
/// 默认的 [Scaffold] 只回顶它自己那一层 [PrimaryScrollController]，
/// 而本应用有多个独立 Navigator 与独立 ScrollController，所以默认实现
/// 找不到正在看的列表，点状态栏就没反应。
///
/// 这里在 MaterialApp 外层监听所有垂直滚动通知，记住最近滚动的
/// ScrollPosition；收到点击事件时先用命中测试找当前屏幕上真正可见、
/// 且已滚动的垂直视口（避免把后台 tab / 详情页背后的首页滚回顶），
/// 全程带异常保护，最后回退到最近滚动记录，保证一定有回顶动作。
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

  static bool _animate(ScrollPosition? position, Duration duration, Curve curve) {
    if (position == null) return false;
    try {
      if (!position.hasPixels || position.pixels <= position.minScrollExtent) {
        return false;
      }
      position.animateTo(
        position.minScrollExtent,
        duration: duration,
        curve: curve,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 命中测试当前屏幕上可见的、已滚动的垂直视口。
  /// 返回与 [preferred] 相同的视口时优先，避免同屏多视口误选。
  static ScrollPosition? _visibleScrolledViewport(ScrollPosition? preferred) {
    try {
      final view = WidgetsBinding.instance.platformDispatcher.implicitView;
      if (view == null) return null;
      final size = view.physicalSize / view.devicePixelRatio;
      ScrollPosition? first;
      for (final fy in [0.16, 0.38, 0.62, 0.84]) {
        for (final fx in [0.25, 0.5, 0.75]) {
          final result = HitTestResult();
          WidgetsBinding.instance.hitTestInView(
            result,
            Offset(size.width * fx, size.height * fy),
            view.viewId,
          );
          for (final entry in result.path) {
            if (entry.target
                case RenderViewportBase(offset: final ScrollPosition p)
                when p.axis == Axis.vertical &&
                    p.hasContentDimensions &&
                    p.pixels > p.minScrollExtent) {
              if (identical(p, preferred)) return p;
              first ??= p;
            }
          }
        }
      }
      return first;
    } catch (_) {
      return null;
    }
  }

  static void scrollToTop() {
    const duration = Duration(milliseconds: 280);
    const curve = Curves.easeOutCubic;
    final position = _lastPosition;
    final context = _lastContext;
    final usable = position != null && (context == null || context.mounted)
        ? position
        : null;

    // 先找当前屏幕可见的已滚动视口；IndexedStack 里后台 tab 的
    // ScrollPosition 可能仍 mounted，只回顶用户正在看的那一层。
    final visible = _visibleScrolledViewport(usable);
    if (visible != null && _animate(visible, duration, curve)) return;

    // 命中测试没找到（例如顶栏/弹层遮挡或无可见滚动视口）时，回退到
    // 最近一次滚动的视口，避免点击状态栏完全没反应。
    if (_animate(usable, duration, curve)) return;
    if (position == null || (context != null && !context.mounted)) {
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
