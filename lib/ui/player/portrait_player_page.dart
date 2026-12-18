import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../../local_store.dart';
import '../../models.dart';
import '../../playback_preferences.dart';
import '../../playback_session.dart';
import '../app_scope.dart';
import '../downloads/download_actions.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/follow_button.dart';
import '../widgets/loading_halo.dart';
import '../widgets/seek_bar.dart';
import 'episode_grid.dart';
import 'fade_presence.dart';
import 'mini_player.dart';
import 'playback_sheets.dart';
import 'playback_handle.dart';
import 'player_surface.dart';
import 'player_video.dart';
import 'swipe_controls.dart';
import '../../haptics.dart';
import '../widgets/app_snack_bar.dart';

String _status(Drama drama) =>
    drama.releaseLabel == '状态未知' ? '' : '${drama.releaseLabel} · ';

class PortraitPlayerPage extends StatefulWidget {
  const PortraitPlayerPage({
    super.key,
    required this.store,
    required this.handle,
    this.onFullscreen,
    this.onMiniWindow,
  });
  final LocalStore store;
  final PlaybackHandle handle;
  final VoidCallback? onFullscreen;
  final VoidCallback? onMiniWindow;

  @override
  State<PortraitPlayerPage> createState() => _PortraitPlayerPageState();
}

class _PortraitPlayerPageState extends State<PortraitPlayerPage>
    with WidgetsBindingObserver {
  late final _pages = PageController(initialPage: _session.index);
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Player? _bound;
  Timer? _hintTimer;
  String _hint = '';
  bool _scrolling = false;
  bool _edgeHinted = false;
  bool _holding = false;
  int _heldIndex = -1;
  bool _dragging = false;
  double? _seekValue;
  double? _seekTarget;
  Timer? _seekTimer;
  Timer? _idleTimer;
  bool _idle = false;
  Timer? _holdTimer;
  Offset? _holdFrom;
  bool _quietSwitch = false;
  late bool _lastPaused = _session.paused;
  late int _lastIndex = _session.index;
  bool _immersive = false;
  EdgeInsets _bars = EdgeInsets.zero;
  final _pointers = <int, Offset>{};
  double? _pinchFrom;
  double _pinchBase = 1;
  double _zoom = 1;
  bool _snapping = false;

  PlaybackSession get _session => widget.handle.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_changed);
    _bind();
    _wake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_changed);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _hintTimer?.cancel();
    _seekTimer?.cancel();
    _idleTimer?.cancel();
    if (_immersive) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.edgeToEdge,
        ).catchError((Object _) {}),
      );
    }
    _pages.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _session.setForeground(playerVisible(state));
  }

  void _bind() {
    final player = _session.player;
    if (identical(player, _bound)) return;
    _bound = player;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    final stream = player.stream;
    _subscriptions.add(
      stream.position.listen((position) {
        final target = _seekTarget;
        if (target != null && (position.inMilliseconds - target).abs() < 1000) {
          _endSeek();
        }
      }),
    );
    for (final changes in [stream.duration, stream.buffering, stream.playing]) {
      _subscriptions.add(changes.listen((_) => _refresh()));
    }
  }

  void _changed() {
    _bind();
    if (_holding && _session.index != _heldIndex) _pressEnd();
    if (!_scrolling &&
        _pages.hasClients &&
        _pages.page?.round() != _session.index) {
      _pages.jumpToPage(_session.index);
    }
    _refresh();
  }

  void _wake() {
    _idleTimer?.cancel();
    _idle = false;
    _quietSwitch = false;
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _idle = true);
    });
  }

  /// 播控是否可见：只由「空闲 / 拖动 / 出错 / 加载」决定。暂停不再把
  /// 播控钉在屏幕上——否则单击永远隐藏不了，用户会以为点击失灵。
  bool get _chromeShown =>
      !_session.store.playbackPreferences.autoHideControls ||
      !_idle ||
      _dragging ||
      _session.error != null ||
      // 缓冲圈嵌在中央键内部，缓冲时必须让播控常显，否则圈跟着按钮一起
      // 淡出，卡住时画面只剩纯黑、什么提示都没有。
      _session.stalled ||
      _session.loading && !_quietSwitch;

  /// 单击画面：显示 / 隐藏播控。暂停交给屏幕中央的按钮。
  void _toggleControls() => setState(() {
    if (_idle) {
      _wake();
    } else {
      _idleTimer?.cancel();
      _idle = true;
    }
  });

  void _syncSystemBars() {
    final immersive =
        !desktopPlatform &&
        _session.store.playbackPreferences.hideSystemBars &&
        !_chromeShown;
    if (immersive == _immersive) return;
    _immersive = immersive;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ).catchError((Object _) {}),
    );
  }

  Widget _chrome(Widget child) {
    final shown = _chromeShown;
    return IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.standard,
        child: child,
      ),
    );
  }

  void _refresh() {
    final switched = _session.index != _lastIndex;
    if (_session.paused != _lastPaused || switched) {
      final quiet = switched && _idle && !_session.paused;
      _lastPaused = _session.paused;
      _lastIndex = _session.index;
      if (quiet) {
        _quietSwitch = true;
      } else {
        _wake();
      }
    }
    if (mounted) setState(() {});
  }

  void _endSeek() {
    _seekTimer?.cancel();
    _seekTarget = null;
    _seekValue = null;
  }

  void _say(String text) {
    _hintTimer?.cancel();
    setState(() => _hint = text);
    _hintTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _hint = '');
    });
  }

  bool _scrolled(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _edgeHinted = false;
      setState(() => _scrolling = true);
    } else if (notification is ScrollUpdateNotification && _scrolling) {
      if (!_edgeHinted && metrics.pixels < metrics.minScrollExtent - 40) {
        _edgeHinted = true;
        _say('已经是第一集');
      } else if (!_edgeHinted &&
          metrics.pixels > metrics.maxScrollExtent + 40) {
        _edgeHinted = true;
        _say('已经是最后一集');
      }
    } else if (notification is ScrollEndNotification) {
      final page = (metrics.pixels / metrics.viewportDimension).round();
      if (_scrolling) setState(() => _scrolling = false);
      if (page != _session.index &&
          page >= 0 &&
          page < _session.detail.episodes.length) {
        unawaited(_session.play(page));
        setState(_wake);
      }
    }
    return false;
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (_scrolling) return;
      final target = _session.index + (event.scrollDelta.dy > 0 ? 1 : -1);
      if (target < 0) return _say('已经是第一集');
      if (target >= _session.detail.episodes.length) {
        return _say('已经是最后一集');
      }
      setState(() => _scrolling = true);
      unawaited(
        _pages.animateToPage(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  double _fitWidth(VideoFit fit, Size video) => fit
      .size(
        MediaQuery.sizeOf(context),
        video,
        MediaQuery.devicePixelRatioOf(context),
      )
      .width;

  (double, double) get _zoomRange {
    final video = _session.videoSize;
    if (video == null || MediaQuery.sizeOf(context).isEmpty) return (1, 1);
    final width = _fitWidth(_session.videoFit, video);
    return (
      _fitWidth(VideoFit.auto, video) / width,
      _fitWidth(VideoFit.crop, video) / width,
    );
  }

  bool get _pinching => _pinchFrom != null;

  double get _span {
    final [first, second, ...] = _pointers.values.toList();
    return (first - second).distance;
  }

  void _pointerDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.position;
    if (_pointers.length == 1) {
      _holdFrom = event.position;
      _holdTimer?.cancel();
      // 默认长按要 500ms 才触发倍速，手感太钝；这里 240ms 就给上。
      _holdTimer = Timer(const Duration(milliseconds: 240), _boostBegin);
      return;
    }
    _holdTimer?.cancel();
    _holdFrom = null;
    if (_pointers.length != 2) return;
    if (_holding) _pressEnd();
    setState(() {
      _pinchFrom = math.max(_span, 1);
      _pinchBase = _zoom;
    });
  }

  void _boostBegin() {
    _holdTimer?.cancel();
    if (!mounted || !_session.ready || _session.paused) return;
    _session.holdBoost();
    unawaited(
      Haptics.playerImpact(_session.store.playbackPreferences.swipeSeekHaptic),
    );
    setState(() {
      _holding = true;
      _heldIndex = _session.index;
    });
  }

  void _pointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.position;
    final origin = _holdFrom;
    if (origin != null && !_holding) {
      // 手指在计时结束前就开始滑动（翻页 / 拖进度）→ 不算长按。
      if ((event.position - origin).distance > 14) {
        _holdTimer?.cancel();
        _holdFrom = null;
      }
    }
    final from = _pinchFrom;
    if (from == null || _pointers.length != 2) return;
    final (low, high) = _zoomRange;
    setState(() => _zoom = (_pinchBase * _span / from).clamp(low, high));
  }

  void _pointerUp(PointerEvent event) {
    _holdTimer?.cancel();
    _holdFrom = null;
    if (_holding) _pressEnd();
    final from = _pinchFrom;
    if (from != null && _pointers.length == 2) _settleZoom();
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty && from != null) setState(() => _pinchFrom = null);
  }

  void _settleZoom() {
    final fit = _session.videoFit;
    final video = _session.videoSize;
    final (low, high) = _zoomRange;
    final threshold = fit == VideoFit.crop
        ? high - (high - low) * .3
        : low + (high - low) * .3;
    final target =
        video == null || high - low <= .01 || (_zoom - _pinchBase).abs() < .05
        ? fit
        : _zoom > threshold
        ? VideoFit.crop
        : VideoFit.auto;
    if (target == fit) return setState(() => _zoom = 1);
    setState(() {
      _snapping = true;
      _zoom *= _fitWidth(fit, video!) / _fitWidth(target, video);
    });
    unawaited(
      _session.setVideoFit(target).catchError((Object _) => _saveFailed()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _snapping = false;
        _zoom = 1;
      });
    });
    unawaited(
      Haptics.playerTick(_session.store.playbackPreferences.swipeSeekHaptic),
    );
    _say(target == VideoFit.crop ? '画面比例：裁切，双指捏合恢复' : '画面比例：自动');
  }

  void _pressEnd() {
    if (!_holding) return;
    _session.endBoost();
    setState(() => _holding = false);
  }

  Future<void> _openSettings() => showPlayerSheet(
    context,
    (_) => PlaybackSettings(
      session: _session,
      onFailure: _saveFailed,
      onMiniWindow: widget.onMiniWindow,
    ),
  );

  Future<void> _openEpisodes() => showPlayerSheet(
    context,
    (_) => _EpisodeSheet(
      session: _session,
      canDownload:
          AppScope.of(context).repository.supportsDownloads &&
          widget.store.canDownload,
      onDownload: (indexes) => unawaited(
        downloadEpisodes(context, widget.store, _session.detail, [
          for (final index in indexes) _session.detail.episodes[index],
        ]),
      ),
    ),
  );

  void _saveFailed() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(appSnackBar(context, content: Text('播放偏好未能保存，请重试')));
  }

  @override
  Widget build(BuildContext context) {
    final dark = playerTheme(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemBars(Brightness.dark),
      child: Theme(
        data: dark,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerUp,
                onPointerCancel: _pointerUp,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _scrolled,
                  child: PageView.builder(
                    controller: _pages,
                    scrollDirection: Axis.vertical,
                    physics: _pinching
                        ? const NeverScrollableScrollPhysics()
                        : const _PagePhysics(),
                    itemCount: _session.detail.episodes.length,
                    itemBuilder: _page,
                  ),
                ),
              ),
              IgnorePointer(ignoring: _scrolling, child: _controls(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, int index) {
    final session = _session;
    final current = index == session.index;
    final player = current
        ? session.player
        : index == session.standbyIndex
        ? session.standby
        : null;
    final waiting = player == null || current && session.loading;
    return Listener(
      onPointerSignal: _wheel,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!waiting)
            ClipRect(
              child: AnimatedScale(
                scale: _zoom,
                duration: _pinching || _snapping
                    ? Duration.zero
                    : Motion.of(context, Motion.medium),
                curve: Motion.standard,
                child: PlayerVideo(
                  key: ValueKey(player),
                  handle: widget.handle,
                  player: player,
                  fit: session.videoFit,
                ),
              ),
            ),
          FadePresence(
            duration: Motion.medium,
            child: waiting
                ? Center(
                    // 光环必须严格居中：中央键里的缓冲光环就是在正中心，
                    // 之前这里用 Column 把集数放在圈上方，圈被顶到中线以下，
                    // 切到缓冲态时会「圈突然上移居中」。
                    child: SizedBox(
                      width: 200,
                      height: 180,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // 切集加载圈统一成中央键同款光晕，别再冒出系统白色小圈。
                          if (current)
                            const LoadingHalo(size: 56, glow: false),
                          // 集数放在圈下方，不参与垂直居中，圈的坐标才不会跟着文字走。
                          Positioned(
                            top: 132,
                            child: Text(
                              '第 ${session.detail.episodes[index].number} 集',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
          ),
          if (current) ...[
            SwipeControls(
              key: const ValueKey('gestures'),
              session: session,
              enabled: !_pinching,
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // 单击显隐播控；长按倍速由外层 Listener 以 240ms 计时，
                  // 不再用默认 500ms 的 onLongPressStart。
                  onTap: _pinching ? null : _toggleControls,
                  // 双击暂停/播放（等价于屏幕中央按钮，省得去点小按钮）。
                  onDoubleTap: _pinching ? null : session.togglePlayback,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final session = _session;
    // 起播阶段与缓冲卡顿统一算作「还在等」：中央键只画 56 光环。
    // - 首帧没出（!painted）：光环。painted 比 started 早得多，画面一出就收。
    // - 已出画面但还没真正播稳（未 started）：不再显示——mpv 起播时 buffering
    //   常为 true、500ms 后会置 stalled，若不排除这段，光环会在出画后多转 1~2 秒。
    // - 真正播放中卡顿（started 且 stalled）：光环。
    final buffering =
        !session.painted || (session.stalled && session.started);
    final live = MediaQuery.paddingOf(context);
    final padding = _bars = EdgeInsets.only(
      top: math.max(_bars.top, live.top),
      bottom: math.max(_bars.bottom, live.bottom),
    );
    final bottom = padding.bottom;
    _syncSystemBars();
    return Stack(
      fit: StackFit.expand,
      children: [
        _chrome(
          const IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: _Shade(height: 130, top: true),
            ),
          ),
        ),
        _chrome(
          const IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _Shade(height: 220, top: false),
            ),
          ),
        ),
        // 屏幕中央的播放 / 暂停按钮：跟着播控一起显隐——单击画面时它必须
        // 和其他控件一起走掉，否则会一直悬在画面中间，看着像点击失灵。
        Center(
          child: IgnorePointer(
            ignoring: !(session.ready && _chromeShown),
            child: AnimatedOpacity(
              opacity: session.ready && _chromeShown ? 1 : 0,
              duration: Motion.of(context, Motion.short),
              curve: Motion.standard,
              child: AnimatedScale(
                scale: session.ready && _chromeShown ? 1 : .86,
                duration: Motion.of(context, Motion.short),
                curve: Motion.enter,
                child: GestureDetector(
                  onTap: () {
                    if (!session.ready) return;
                    unawaited(Haptics.tick());
                    setState(_wake);
                    session.togglePlayback();
                  },
                  // 缓冲时圆底与暂停图标一起淡出，只留一圈 56 的光环——与起播等待态
                  // 的「第 N 集 + 56 光环」同尺寸。以前这里是 72 圆底 + 54 光环 +
                  // 暂停图标，从等待态切过来会「小圈闪一下、变成带暂停按钮的大圈」。
                  child: SizedBox(
                    width: 92,
                    height: 92,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedOpacity(
                          opacity: buffering ? 0 : 1,
                          duration: Motion.of(context, Motion.short),
                          child: Container(
                            // 与加载光环同直径(56)：等待态是空圈，播放态是同一圈里
                            // 塞入暂停/播放图标，尺寸不变，就不会「小圈突然变大圈」。
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .38),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .22),
                              ),
                            ),
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: Motion.of(context, Motion.short),
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                      scale: animation,
                                      child: FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                    ),
                                child: Icon(
                                  session.paused
                                      ? Icons.play_arrow_rounded
                                      : Icons.pause_rounded,
                                  key: ValueKey(session.paused),
                                  size: 26,
                                  color: Colors.white.withValues(alpha: .92),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (buffering)
                          const IgnorePointer(
                            child: LoadingHalo(size: 56, glow: false),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        FadePresence(
          duration: Motion.medium,
          child: switch (session.error) {
            final error? => PlaybackFailure(session: session, error: error),
            null => null,
          },
        ),
        if (bottom > 0)
          Positioned(
            key: const ValueKey('system-gesture-guard'),
            left: 0,
            right: 0,
            bottom: 0,
            height: bottom,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleControls,
              onVerticalDragStart: (_) {},
            ),
          ),
        Positioned(
          key: const ValueKey('header'),
          left: 4,
          right: 12,
          top: padding.top,
          height: 56,
          child: _chrome(_header()),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom + 140,
          child: FadePresence(
            scaleFrom: .9,
            child: _dragging
                ? IgnorePointer(
                    child: Center(child: _seekBubble(_seekValue ?? 0)),
                  )
                : null,
          ),
        ),
        Positioned(
          key: const ValueKey('progress'),
          left: 16,
          right: 16,
          bottom: bottom + 60,
          height: 34,
          child: _chrome(_progress(context)),
        ),
        // 选集 / 清晰度 / 倍速：三个快捷按钮放在同一排，
        // 全屏按钮仍固定在最右，三者按 1.4 : 1 : 1 分配宽度。
        Positioned(
          key: const ValueKey('quickSettings'),
          left: 16,
          right: widget.onFullscreen == null ? 16 : 68,
          bottom: bottom + 16,
          height: 44,
          child: _chrome(_quickSettings()),
        ),
        if (widget.onFullscreen case final onFullscreen?)
          Positioned(
            key: const ValueKey('fullscreen'),
            right: 16,
            bottom: bottom + 16,
            width: 44,
            height: 44,
            child: _chrome(
              IconButton(
                onPressed: () {
                  setState(_wake);
                  onFullscreen();
                },
                icon: const Icon(Icons.fullscreen_rounded),
                color: Colors.white,
                tooltip: '全屏',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: padding.top + 76,
          child: FadePresence(
            child: _holding
                ? IgnorePointer(child: Center(child: _boostBadge()))
                : null,
          ),
        ),
        FadePresence(
          child: _hint.isEmpty
              ? null
              : IgnorePointer(
                  child: Align(
                    alignment: const Alignment(0, -.5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .72),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _hint,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        if (session.saveWarning case final warning?)
          Positioned(
            top: padding.top + 64,
            left: 12,
            right: 12,
            child: Material(
              color: const Color(0xE6322424),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        warning,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: session.saveProgress,
                      child: const Text('重试保存'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _header() {
    final session = _session;
    const shadow = [Shadow(color: Color(0x66000000), blurRadius: 2)];
    return Row(
      spacing: 2,
      children: [
        IconButton(
          onPressed: () => unawaited(Navigator.maybePop(context)),
          icon: const Icon(Icons.arrow_back_rounded),
          color: Colors.white,
          tooltip: '返回',
          style: IconButton.styleFrom(fixedSize: const Size.square(48)),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                session.detail.drama.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  shadows: shadow,
                ),
              ),
              Text(
                '第 ${session.episode.number} 集',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .78),
                  fontSize: 12,
                  shadows: shadow,
                ),
              ),
            ],
          ),
        ),
        FollowIcon(
          store: widget.store,
          drama: session.detail.drama,
          color: Colors.white,
          activeColor: Theme.of(context).colorScheme.primaryFixedDim,
        ),
        // 播放设置原来靠「长按画面中间」触发，太隐蔽；改成顶栏图标，
        // 和横屏页的齿轮位置一致。
        IconButton(
          onPressed: () {
            setState(_wake);
            unawaited(_openSettings());
          },
          icon: const Icon(Icons.settings_rounded),
          color: Colors.white,
          tooltip: '播放设置',
          style: IconButton.styleFrom(fixedSize: const Size.square(44)),
        ),
      ],
    );
  }

  Widget _seekBubble(double value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .5),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text.rich(
      TextSpan(
        text: formatClock(Duration(milliseconds: value.round())),
        children: [
          TextSpan(
            text: ' / ${formatClock(_session.player.state.duration)}',
            style: TextStyle(color: Colors.white.withValues(alpha: .6)),
          ),
        ],
      ),
      style: const TextStyle(
        color: Colors.white,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );

  Widget _progress(BuildContext context) => PlaybackProgressBuilder(
    player: _session.player,
    active: _chromeShown,
    builder: _progressBar,
  );

  Widget _progressBar(BuildContext context) {
    final session = _session;
    final state = session.player.state;
    final duration = state.duration;
    final seekable = session.ready && duration > Duration.zero;
    final max = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final position = (_seekValue ?? state.position.inMilliseconds.toDouble())
        .clamp(0.0, max);
    return SeekBar(
      value: position,
      duration: duration.inMilliseconds.toDouble(),
      buffered: state.buffer.inMilliseconds.toDouble(),
      enabled: seekable,
      onStart: (value) {
        _seekTimer?.cancel();
        _seekTarget = null;
        setState(() {
          _dragging = true;
          _seekValue = value;
        });
      },
      onChanged: (value) => setState(() => _seekValue = value),
      onEnd: (value) {
        _dragging = false;
        _wake();
        if (seekable) {
          _seekTarget = value;
          _seekTimer?.cancel();
          _seekTimer = Timer(const Duration(seconds: 2), () {
            if (mounted) setState(_endSeek);
          });
          unawaited(session.seekTo(Duration(milliseconds: value.round())));
          setState(() {});
        } else {
          setState(_endSeek);
        }
      },
    );
  }

  /// 底部一排：选集 + 清晰度 + 倍速，三项同款胶囊、同排显示。
  /// 当前值直接显示在按钮上，点开是和播放设置同款底部面板。
  Widget _quickSettings() {
    final session = _session;
    final ready = session.ready;
    final count = session.detail.episodes.length;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          flex: 14,
          child: _quickCap(
            icon: Icons.view_list_rounded,
            label: '选集',
            value: '共 $count 集',
            enabled: count > 0,
            onTap: _openEpisodes,
          ),
        ),
        Expanded(
          flex: 10,
          child: _quickCap(
            icon: Icons.tune_rounded,
            label: '清晰度',
            value: session.qualityLabel,
            enabled: ready && !session.local,
            onTap: _openQuality,
          ),
        ),
        Expanded(
          flex: 10,
          child: _quickCap(
            icon: Icons.speed_rounded,
            label: '倍速',
            value: '${session.speed}x',
            enabled: ready,
            onTap: _openSpeed,
          ),
        ),
      ],
    );
  }

  Widget _quickCap({
    required IconData icon,
    required String label,
    required String value,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final dim = enabled ? 1.0 : .45;
    return Material(
      color: Colors.white.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Row(
            spacing: 6,
            children: [
              Icon(icon, size: 16, color: Colors.white.withValues(alpha: dim)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .62 * dim),
                        fontSize: 10,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: dim),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openQuality() async {
    final session = _session;
    setState(_wake);
    await showPlayerSheet(
      context,
      (_) => _QuickChoiceSheet<int>(
        title: '清晰度',
        values: [...session.qualities, 0],
        selected: session.quality,
        label: (value) => value == 0 ? '自动' : '${value}P',
        onSelected: (value) => unawaited(session.setQuality(value)),
      ),
    );
  }

  Future<void> _openSpeed() async {
    final session = _session;
    setState(_wake);
    await showPlayerSheet(
      context,
      (_) => _QuickChoiceSheet<double>(
        title: '倍速播放',
        values: playbackSpeedOptions(session.speed).reversed.toList(),
        selected: session.speed,
        label: (value) => '${value}x',
        onSelected: (value) => unawaited(session.setSpeed(value)),
      ),
    );
  }

  Widget _boostBadge() => Container(
    height: 32,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .5),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        const Icon(Icons.fast_forward_rounded, size: 16, color: Colors.white),
        Text(
          '${_session.store.playbackPreferences.boostLabel}播放中',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// 竖屏清晰度 / 倍速共用的选项面板，沿用软件现有的深色 sheet 风格。
class _QuickChoiceSheet<T> extends StatelessWidget {
  const _QuickChoiceSheet({
    required this.title,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final String title;
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final void Function(T) onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          children: [
            Expanded(child: Text(title, style: sheetTitle)),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
              tooltip: '关闭',
            ),
          ],
        ),
        Flexible(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: values.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final value = values[index];
              final active = value == selected;
              return Material(
                color: active
                    ? colors.primaryContainer
                    : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    onSelected(value);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Text(
                          label(value),
                          style: TextStyle(
                            color: active
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                            fontSize: 15,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        if (active)
                          Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: colors.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PagePhysics extends BouncingScrollPhysics {
  const _PagePhysics({super.parent});

  @override
  _PagePhysics applyTo(ScrollPhysics? ancestor) =>
      _PagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: .5, stiffness: 400, ratio: 1);
}

class _Shade extends StatelessWidget {
  const _Shade({required this.height, required this.top});
  final double height;
  final bool top;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.bottomCenter,
          end: top ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [
            Color(top ? 0x8C000000 : 0xA6000000),
            const Color(0x00000000),
          ],
        ),
      ),
    ),
  );
}

class _EpisodeSheet extends StatefulWidget {
  const _EpisodeSheet({
    required this.session,
    required this.canDownload,
    required this.onDownload,
  });
  final PlaybackSession session;
  final bool canDownload;
  final ValueChanged<List<int>> onDownload;

  @override
  State<_EpisodeSheet> createState() => _EpisodeSheetState();
}

class _EpisodeSheetState extends State<_EpisodeSheet> {
  final _selected = <int>{};
  bool _selecting = false;

  PlaybackSession get _session => widget.session;

  void _select(bool selecting) => setState(() {
    _selecting = selecting;
    _selected.clear();
  });

  @override
  Widget build(BuildContext context) {
    final episodes = _session.detail.episodes;
    final drama = _session.detail.drama;
    final colors = Theme.of(context).colorScheme;
    final all = _selected.length == episodes.length;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(false);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            children: _selecting
                ? [
                    Expanded(
                      child: Text(
                        '已选 ${_selected.length} 集',
                        style: sheetTitle,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _select(false),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        all
                            ? _selected.clear()
                            : _selected.addAll(
                                List.generate(episodes.length, (i) => i),
                              );
                      }),
                      child: Text(all ? '取消全选' : '全选'),
                    ),
                    FilledButton(
                      onPressed: _selected.isEmpty
                          ? null
                          : () {
                              final indexes = _selected.toList()..sort();
                              Navigator.pop(context);
                              widget.onDownload(indexes);
                            },
                      child: const Text('下载'),
                    ),
                  ]
                : [
                    const Text('选集', style: sheetTitle),
                    Expanded(
                      child: Text(
                        '${_status(drama)}共 ${episodes.length} 集',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (widget.canDownload)
                      IconButton(
                        onPressed: () => _select(true),
                        icon: const Icon(Icons.download_rounded),
                        tooltip: '下载选集',
                      ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                      tooltip: '关闭',
                    ),
                  ],
          ),
          if (!_selecting && _session.detail.seasons.length > 1)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                itemCount: _session.detail.seasons.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final season = _session.detail.seasons[index];
                  final selected =
                      season.drama.id == _session.detail.drama.id;
                  return ChoiceChip(
                    label: Text(season.label),
                    selected: selected,
                    onSelected: (_) {
                      if (selected) return;
                      Navigator.pop(context);
                      unawaited(_session.playSeason(season));
                    },
                  );
                },
              ),
            ),
          Expanded(
            child: ListenableBuilder(
              listenable: _session,
              builder: (context, _) => EpisodeGrid(
                episodes: episodes,
                current: _session.index,
                selecting: _selecting,
                selected: _selected,
                touch: true,
                onSelectionChanged: () => setState(() {}),
                onPick: (index) {
                  Navigator.pop(context);
                  if (index != _session.index) {
                    unawaited(_session.play(index));
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
