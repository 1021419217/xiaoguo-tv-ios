import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// DawnUI · 02 Instant · Toast Stack（通知堆叠）的 Flutter 移植。
///
/// 参数照抄 DawnUI 原件，但**锚点翻转到底部**（2027-01-01 刘总纠正）：
/// DawnUI 那套「顶部中央落下」会直接压在顶部的站源/搜索/分类条上，
/// 小果顶部全是常驻操作控件，不能在那叠。小果统一改为底部中央、
/// 浮在底部玻璃胶囊导航栏之上（[ToastStack.bottomInset] 避让）：
/// - 新通知从下方升起：`translateY(+36px) scale(1.04)` → `translateY(0) scale(1)`，
///   弹簧 `cubic-bezier(.34,1.56,.64,1)` 走 0.55s，透明度 0 → 1 走 0.4s；
/// - 旧通知被推向后层（往上退）：`translateY(-i * 9px) scale(1 - i * .08)`、
///   `opacity = 1 - i * .3`，i > 2 隐藏；最多保留 4 条；
/// - 变换原点在底部中央（CSS `transform-origin: 50% 100%`）。
/// - 材质：深色玻璃（BackdropFilter 模糊 + 半透底 + 发丝描边），与底部胶囊同语言。
///
/// 由 [ToastStack.instance] 托管一个根 Overlay 上的常驻宿主，
/// 全 App 的提示统一经 `appToast(context, ...)`（app_snack_bar.dart）进入本栈。
class ToastData {
  const ToastData({
    required this.width,
    required this.content,
    required this.duration,
    this.action,
    this.persist = false,
  });

  /// 提示条宽度（由 appToast 按文案实测，禁止撑满整行）。
  final double width;
  final Widget content;
  final Duration duration;
  final SnackBarAction? action;

  /// 同 SnackBar.persist：true 时点动作按钮后提示条不收起。
  final bool persist;
}

class _ToastItem {
  _ToastItem({required this.id, required this.data});
  final int id;
  final ToastData data;
  bool leaving = false;
  Timer? life;
  Timer? exit;

  /// 悬停暂停用：本轮倒计时起点与暂停后剩余时长。
  DateTime? startedAt;
  Duration? remaining;
}

class _ToastStore extends ChangeNotifier {
  /// 新的在前（index 0 是栈顶）。
  final List<_ToastItem> items = <_ToastItem>[];
  int _next = 0;

  void add(ToastData data) {
    final item = _ToastItem(id: _next++, data: data);
    items.insert(0, item);
    // DawnUI：list.length > 4 时把最旧的丢掉。
    while (items.length > 4) {
      _cancel(items.removeLast());
    }
    item.startedAt = DateTime.now();
    item.life = Timer(data.duration, () => dismiss(item));
    notifyListeners();
  }

  /// 悬停时暂停倒计时（accessibility.md › Cognitive：别用计时器催人读提示）。
  void pause(_ToastItem item) {
    final started = item.startedAt;
    if (item.leaving || item.life == null || started == null) return;
    item.life!.cancel();
    item.life = null;
    final left = item.data.duration - DateTime.now().difference(started);
    item.remaining = left.isNegative ? Duration.zero : left;
    item.startedAt = null;
  }

  /// 悬停离开后从剩余时长接着走。
  void resume(_ToastItem item) {
    if (item.leaving || item.life != null || !items.contains(item)) return;
    final left = item.remaining;
    if (left == null) return;
    item.remaining = null;
    item.startedAt = DateTime.now();
    item.life = Timer(left, () => dismiss(item));
  }

  void dismiss(_ToastItem item) {
    if (item.leaving || !items.contains(item)) return;
    item.leaving = true;
    item.life?.cancel();
    item.exit?.cancel();
    // 退场动画 280ms，结束后从列表移除（稍留 20ms 余量）。
    item.exit = Timer(const Duration(milliseconds: 300), () {
      item.exit = null;
      items.remove(item);
      notifyListeners();
    });
    notifyListeners();
  }

  void _cancel(_ToastItem item) {
    item.life?.cancel();
    item.life = null;
    item.exit?.cancel();
    item.exit = null;
  }

  void dismissAll() {
    for (final item in [...items]) {
      dismiss(item);
    }
  }

  @override
  void dispose() {
    for (final item in items) {
      _cancel(item);
    }
    items.clear();
    super.dispose();
  }
}

/// 全局通知栈：持有唯一的根 Overlay 宿主，任何页面、弹层之上都能弹。
class ToastStack {
  ToastStack._();
  static final ToastStack instance = ToastStack._();

  /// 底部避让高度：有底部玻璃胶囊导航栏时为 88（胶囊 64 + 底边距 24），
  /// 被上覆页面盖住或无底栏（宽屏侧栏）时为 0。由 AppShell 在布局后写入。
  final ValueNotifier<double> bottomInset = ValueNotifier<double>(0);

  final _ToastStore _store = _ToastStore();
  OverlayEntry? _entry;

  void show(BuildContext context, ToastData data) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final entry = _entry;
    if (entry == null || !entry.mounted) {
      final next = OverlayEntry(builder: (_) => _ToastHost(store: _store));
      _entry = next;
      overlay.insert(next);
      // 宿主下一帧才 build，首次构建会直接读取 _store.items，这里不会丢第一条。
    }
    _store.add(data);
  }

  /// 收起当前所有提示。
  void dismissAll() => _store.dismissAll();
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.store});
  final _ToastStore store;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.store,
        ToastStack.instance.bottomInset,
      ]),
      builder: (context, _) {
        final items = widget.store.items;
        if (items.isEmpty) {
          return const IgnorePointer(child: SizedBox.shrink());
        }
        // 浮在底部安全区与底部玻璃胶囊之上，绝不压到导航栏。
        final safe = MediaQuery.paddingOf(context).bottom;
        final bottom =
            12.0 + math.max(ToastStack.instance.bottomInset.value, safe);
        return Positioned.fill(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 旧的先画、最新的最后画，最新的一条压在最上层（DawnUI zIndex = 10 - i）。
              for (var i = items.length - 1; i >= 0; i--)
                Positioned(
                  bottom: bottom,
                  left: 0,
                  right: 0,
                  child: Center(
                    // 鼠标停在这条上时暂停倒计时，移开再接着走。
                    child: MouseRegion(
                      onEnter: (_) => widget.store.pause(items[i]),
                      onExit: (_) => widget.store.resume(items[i]),
                      child: _ToastItemView(
                        key: ValueKey<int>(items[i].id),
                        data: items[i].data,
                        index: i,
                        leaving: items[i].leaving,
                        onTap: () => widget.store.dismiss(items[i]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ToastItemView extends StatefulWidget {
  const _ToastItemView({
    super.key,
    required this.data,
    required this.index,
    required this.leaving,
    required this.onTap,
  });

  final ToastData data;
  final int index;
  final bool leaving;
  final VoidCallback onTap;

  @override
  State<_ToastItemView> createState() => _ToastItemViewState();
}

class _ToastItemViewState extends State<_ToastItemView>
    with SingleTickerProviderStateMixin {
  // DawnUI：transform .55s cubic-bezier(.34,1.56,.64,1)，opacity .4s ease。
  static const Curve _spring = Cubic(0.34, 1.56, 0.64, 1);
  static const Curve _ease = Cubic(0.25, 0.1, 0.25, 1);
  static const Curve _leaveCurve = Cubic(0.4, 0, 1, 1);
  static const Duration _move = Duration(milliseconds: 550);
  static const Duration _leave = Duration(milliseconds: 280);
  // 底部锚定：新通知从下方升起，旧的往上退。
  static const double _enterDy = 36;
  static const double _enterScale = 1.04;
  static const double _leaveDy = 28;

  late final AnimationController _c;

  double _fromDy = 0;
  double _fromScale = 1;
  double _fromOpacity = 0;
  double _toDy = 0;
  double _toScale = 1;
  double _toOpacity = 1;
  bool _exit = false;

  // 堆叠参数：translateY(-i*9) scale(1-i*.08)，opacity i>2 ? 0 : 1-i*.3。
  static double _dyOf(int i) => -i * 9.0;
  static double _scaleOf(int i) => 1 - i * 0.08;
  static double _opacityOf(int i) => i > 2 ? 0.0 : 1 - i * 0.3;

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  double _transformT(double raw) =>
      _exit ? _leaveCurve.transform(raw) : _spring.transform(raw);

  double _opacityT(double raw) {
    if (_exit) return _leaveCurve.transform(raw);
    // 0.55s 的行程里前 0.4s 把透明度走完。
    final v = (raw * _move.inMilliseconds / 400).clamp(0.0, 1.0);
    return _ease.transform(v);
  }

  ({double dy, double scale, double opacity}) _sample() {
    final raw = _c.value;
    final tt = _transformT(raw);
    final ot = _opacityT(raw);
    return (
      dy: _lerp(_fromDy, _toDy, tt),
      scale: _lerp(_fromScale, _toScale, tt),
      opacity: _lerp(_fromOpacity, _toOpacity, ot).clamp(0.0, 1.0),
    );
  }

  void _aim(double dy, double scale, double opacity, Duration duration, bool exit) {
    final now = _sample();
    _fromDy = now.dy;
    _fromScale = now.scale;
    _fromOpacity = now.opacity;
    _toDy = dy;
    _toScale = scale;
    _toOpacity = opacity;
    _exit = exit;
    _c.duration = duration;
    _c.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _move);
    if (widget.leaving) {
      _fromDy = _dyOf(widget.index);
      _fromScale = _scaleOf(widget.index);
      _fromOpacity = _opacityOf(widget.index);
      _toDy = _leaveDy;
      _toScale = 0.96;
      _toOpacity = 0;
      _exit = true;
      _c.duration = _leave;
      _c.forward();
    } else {
      // 入场：从上方落入。
      _fromDy = _enterDy;
      _fromScale = _enterScale;
      _fromOpacity = 0;
      _toDy = _dyOf(widget.index);
      _toScale = _scaleOf(widget.index);
      _toOpacity = _opacityOf(widget.index);
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _ToastItemView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving) {
      if (oldWidget.leaving) return;
      _aim(_leaveDy, 0.96, 0, _leave, true);
      return;
    }
    if (widget.index == oldWidget.index) return;
    // 栈位变化：从当前画面值接续弹簧，不跳变。
    _aim(
      _dyOf(widget.index),
      _scaleOf(widget.index),
      _opacityOf(widget.index),
      _move,
      false,
    );
  }

  @override
  void dispose() {
    // 弹簧入场/退场动画中也可能被销毁：先停再释放，避免 mixin 的
    // active-ticker assert 中断 dispose、留下悬空的 TickerMode 监听器。
    _c.stop();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final snack = theme.snackBarTheme;
    // Increase Contrast（liquid-glass.md › Review checklist #5）：底色转不透明、
    // 描边提到 0.6，不再靠玻璃撑对比。
    final high = MediaQuery.highContrastOf(context);
    final bg = high
        ? const Color(0xFF1C1D20)
        : (snack.backgroundColor ??
              Colors.black.withValues(alpha: dark ? 0.72 : 0.80));
    final border = high
        ? BorderSide(color: Colors.white.withValues(alpha: 0.6))
        : ((snack.shape is RoundedRectangleBorder &&
                  (snack.shape as RoundedRectangleBorder).side.style !=
                      BorderStyle.none)
              ? (snack.shape as RoundedRectangleBorder).side
              : BorderSide(color: Colors.white.withValues(alpha: 0.22)));
    final textStyle = snack.contentTextStyle ??
        const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.3,
        );
    final action = widget.data.action;
    final actionColor =
        action?.textColor ?? snack.actionTextColor ?? const Color(0xFF8EC5FF);

    final radius = BorderRadius.circular(22);
    final surface = Container(
      width: widget.data.width,
      constraints: const BoxConstraints(minHeight: 44),
      // 垂直 padding 挪到正文上：action 的 44 高命中区不把卡片撑高。
      padding: EdgeInsets.only(left: 16, right: action == null ? 16 : 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.fromBorderSide(border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: DefaultTextStyle(
                style: textStyle,
                child: widget.data.content,
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                action.onPressed();
                if (!widget.data.persist) widget.onTap();
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: ConstrainedBox(
                  // accessibility.md › Mobility：命中区至少 44×44
                  // （原来约 31×25.5pt，连 28×28 下限都没到）。
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        action.label,
                        style: textStyle.copyWith(
                          color: actionColor,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final glass = ClipRRect(
      borderRadius: radius,
      child: high
          // highContrast 时底色已不透明，模糊无意义（liquid-glass.md › Flutter）。
          ? surface
          : BackdropFilter(
              // liquid-glass.md › Flutter：regular 参考 20–40。
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: surface,
            ),
    );

    final card = Semantics(
      container: true,
      // 读屏播报：提示是动态插入的（accessibility.md › Vision）。
      liveRegion: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              // DawnUI：0 8px 16px rgba(0,0,0,.5)，按明暗略收；再补一层贴地短影压住下沿。
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.46 : 0.30),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: glass,
        ),
      ),
    );

    // 减弱动效（accessibility.md › Reduce Motion）：不做位移/缩放/淡入，直接到终态。
    if (Motion.reduced(context)) return card;

    return AnimatedBuilder(
      animation: _c,
      child: card,
      builder: (context, child) {
        final s = _sample();
        return Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translate(0.0, s.dy)
            ..scale(s.scale, s.scale),
          child: Opacity(opacity: s.opacity, child: child),
        );
      },
    );
  }
}
