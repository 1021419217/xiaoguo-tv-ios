import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../../app_device.dart';
import '../../local_store.dart';
import '../../picture_in_picture.dart';
import '../../playback_session.dart';
import '../app_scope.dart';
import '../theme/motion.dart';
import 'landscape_player_page.dart';
import 'mini_player.dart';
import 'playback_handle.dart';
import 'player_page.dart';
import 'portrait_player_page.dart';
import 'television_player_page.dart';
import 'window_fullscreen.dart';

class PlaybackPage extends StatefulWidget {
  const PlaybackPage({super.key, required this.store, required this.handle});
  final LocalStore store;
  final PlaybackHandle handle;

  @override
  State<PlaybackPage> createState() => _PlaybackPageState();
}

class _PlaybackPageState extends State<PlaybackPage> {
  final _padFullscreen = ValueNotifier(false);
  bool _windowFullscreen = false;
  final _pageScope = FocusScopeNode(debugLabel: 'playbackPage');
  final _pip = PictureInPicture.instance;
  late bool _wideVideo = _measure();
  MediaQueryData? _media;
  bool _shown = false;
  Player? _bound;
  StreamSubscription<bool>? _playing;
  /// 自动横屏只做一次：避免用户手动转回竖屏后，尺寸变化又把屏幕拉回横屏。
  bool _autoLandscapeApplied = false;

  PlaybackSession get _session => widget.handle.session;

  bool _measure() => _session.aspectKnown && _session.aspectRatio >= 1;

  bool get _television =>
      AppScope.formFactorOf(context) == FormFactor.television;

  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
    _padFullscreen.addListener(_padFullscreenChanged);
    _pip.addListener(_pipChanged);
    _pip.onAction = _action;
    _bind();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sync();
      _maybeAutoLandscape();
    });
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    _pip.removeListener(_pipChanged);
    if (_pip.onAction == _action) _pip.onAction = null;
    _pip.clear();
    if (_pip.window) unawaited(_restore());
    unawaited(_playing?.cancel());
    _pageScope.dispose();
    if (_padFullscreen.value) _applyPadFullscreen(false);
    _padFullscreen.dispose();
    unawaited(AppDevice.resetBrightness());
    if (!desktopPlatform) unawaited(AppDevice.releaseOrientation());
    widget.handle.dispose();
    super.dispose();
  }

  void _changed() {
    _bind();
    _sync();
    final wide = _measure();
    if (wide != _wideVideo) {
      setState(() => _wideVideo = wide);
      // 自动横屏看过横屏视频后，如果切到下一集是竖屏视频，要把方向放回来，
      // 否则竖屏视频会卡在锁定横屏的屏幕里，只剩一小条画面。
      if (!wide && _autoLandscapeApplied) {
        _autoLandscapeApplied = false;
        unawaited(AppDevice.releaseOrientation());
      }
    }
    _maybeAutoLandscape();
  }

  /// 横屏视频默认横屏播放：视频尺寸确认是横屏后切到锁定横屏。
  /// 只在手机形态、非电视、视频宽高比 >= 1 时触发一次；退出播放时由
  /// LandscapePlayerPage.dispose() 释放方向，不会把系统卡在横屏。
  void _maybeAutoLandscape() {
    if (_autoLandscapeApplied ||
        !mounted ||
        !widget.store.playbackPreferences.autoLandscapeForWide ||
        !_wideVideo ||
        _television ||
        AppScope.formFactorOf(context) != FormFactor.phone) {
      return;
    }
    _autoLandscapeApplied = true;
    unawaited(
      AppDevice.setPlayerOrientation(PlayerOrientation.lockedLandscape),
    );
  }

  /// 两个开关互斥：设置页会同步关闭另一个，这里再兜底一次，防止旧配置
  /// 同时打开时两边打架。自动横屏优先。
  bool get _portraitStyleForWide {
    final preferences = widget.store.playbackPreferences;
    return preferences.portraitStyleForWide &&
        !preferences.autoLandscapeForWide;
  }

  void _bind() {
    final player = _session.player;
    if (identical(player, _bound)) return;
    _bound = player;
    unawaited(_playing?.cancel());
    _playing = player.stream.playing.listen((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    final session = _session;
    final playing = session.player.state.playing;
    _pip.update(
      aspectRatio: session.aspectRatio,
      playing: playing,
      hasPrevious: session.hasPrevious,
      hasNext: session.hasNext,
      autoEnter:
          playing &&
          !_television &&
          widget.store.playbackPreferences.autoPictureInPicture,
    );
    _pip.resize(session.aspectRatio);
  }

  void _pipChanged() {
    if (!mounted) return;
    final shown = _pip.shown;
    if (shown && !_shown) _closeRoutesAbove();
    if (!shown && _shown) _pageScope.requestFocus();
    _shown = shown;
    if (!_television) {
      _session.setForeground(
        playerVisible(WidgetsBinding.instance.lifecycleState),
      );
    }
    _sync();
    setState(() {});
  }

  void _closeRoutesAbove() {
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) return;
    Navigator.of(context).popUntil((other) => other == route);
  }

  void _action(String action) {
    switch (action) {
      case 'toggle':
        _session.togglePlayback();
      case 'previous':
        unawaited(_session.previous());
      case 'next':
        unawaited(_session.next());
    }
  }

  Future<void> _enterMini() async {
    _closeRoutesAbove();
    await _pip.enter(_session.aspectRatio, frame: widget.store.miniWindow);
  }

  Future<void> _restore() async {
    final frame = await _pip.exit();
    if (frame != null) {
      unawaited(widget.store.setMiniWindow(frame).catchError((Object _) {}));
    }
  }

  Future<void> _close() async {
    await _restore();
    if (mounted) Navigator.pop(context);
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final size = MediaQuery.sizeOf(context);
    final form = AppScope.formFactorOf(context);
    if (!desktopPlatform ||
        form != FormFactor.window && form != FormFactor.pad ||
        _padFullscreen.value ||
        _windowFullscreen ||
        size.width > size.height ||
        key != LogicalKeyboardKey.f11 &&
            key != LogicalKeyboardKey.enter &&
            key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _padFullscreen.value = true;
    return KeyEventResult.handled;
  }

  void _padFullscreenChanged() {
    _applyPadFullscreen(_padFullscreen.value);
    setState(() {});
  }

  void _applyPadFullscreen(bool full) {
    if (desktopPlatform) {
      unawaited(setWindowFullScreen(full));
      return;
    }
    unawaited(
      AppDevice.setPlayerOrientation(
        full ? PlayerOrientation.lockedLandscape : PlayerOrientation.auto,
      ),
    );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ).catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = MediaQuery.of(context);
    final shown = _pip.shown || _pip.leaving && live.size != _media?.size;
    if (!shown || _media == null) _media = live;
    return Stack(
      fit: StackFit.expand,
      children: [
        FocusScope(
          node: _pageScope,
          autofocus: true,
          onKeyEvent: _key,
          child: Offstage(
            offstage: shown,
            child: MediaQuery(
              data: _media!,
              // 横竖屏切换时页面布局会整体替换（竖屏页 ↔ 横屏页），
              // 用一次短促的淡入 + 轻缩放盖掉硬切感；普通刷新不重播。
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_pageKind(context)),
                tween: Tween(begin: 0, end: 1),
                duration: Motion.reduced(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                curve: Motion.standard,
                builder: (context, t, child) => Transform.scale(
                  scale: .975 + .025 * t,
                  child: Opacity(
                    opacity: .68 + .32 * t,
                    child: child,
                  ),
                ),
                child: Builder(builder: _page),
              ),
            ),
          ),
        ),
        if (shown)
          _pip.window
              ? MiniWindowView(
                  handle: widget.handle,
                  onRestore: () => unawaited(_restore()),
                  onClose: () => unawaited(_close()),
                )
              : PictureInPictureView(handle: widget.handle),
      ],
    );
  }

  /// 与 [_page] 的分支一一对应，只在横竖屏 / 布局形态真正切换时变化，
  /// 作为转场动画的 key，避免普通 setState 反复触发淡入。
  String _pageKind(BuildContext context) {
    final form = AppScope.formFactorOf(context);
    if (desktopPlatform) {
      final size = MediaQuery.sizeOf(context);
      return switch (form) {
        FormFactor.phone => _wideVideo ? 'wide' : 'tall',
        FormFactor.pad => 'pad',
        FormFactor.window when !_windowFullscreen &&
            (_padFullscreen.value || size.width <= size.height) => 'pad',
        FormFactor.window => 'window',
        FormFactor.television => 'tv',
      };
    }
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final portraitStyle = _portraitStyleForWide;
    return switch (form) {
      FormFactor.pad || FormFactor.window => 'pad',
      FormFactor.television => 'tv',
      FormFactor.phone when _wideVideo && !(portraitStyle && !landscape) ||
          landscape => 'wide',
      FormFactor.phone => 'tall',
    };
  }

  Widget _page(BuildContext context) {
    final form = AppScope.formFactorOf(context);
    final mini = _pip.available ? () => unawaited(_enterMini()) : null;
    if (desktopPlatform) {
      final size = MediaQuery.sizeOf(context);
      return switch (form) {
        FormFactor.phone when _wideVideo => LandscapePlayerPage(
          store: widget.store,
          handle: widget.handle,
          onMiniWindow: mini,
        ),
        FormFactor.phone => PortraitPlayerPage(
          store: widget.store,
          handle: widget.handle,
          onMiniWindow: mini,
        ),
        FormFactor.pad => _padPage(context, mini),
        FormFactor.window
            when !_windowFullscreen &&
                (_padFullscreen.value || size.width <= size.height) =>
          _padPage(context, mini),
        FormFactor.window => PlayerPage(
          store: widget.store,
          handle: widget.handle,
          onWindowFullscreen: (value) => _windowFullscreen = value,
          onMiniWindow: mini,
        ),
        FormFactor.television => TelevisionPlayerPage(handle: widget.handle),
      };
    }
    final portraitStyle = _portraitStyleForWide;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return switch (form) {
      FormFactor.pad || FormFactor.window => _padPage(context, mini),
      FormFactor.phone when _wideVideo && !(portraitStyle && !landscape) =>
        LandscapePlayerPage(
          store: widget.store,
          handle: widget.handle,
          onMiniWindow: mini,
        ),
      // 竖屏视频点全屏后已锁到横屏：必须真正切到横屏播放页，否则仍停在竖屏页，
      // 既没有「转回竖屏」的按钮，也回不到竖屏（一直横着）。
      FormFactor.phone when landscape => LandscapePlayerPage(
        store: widget.store,
        handle: widget.handle,
        onMiniWindow: mini,
      ),
      FormFactor.phone => PortraitPlayerPage(
        store: widget.store,
        handle: widget.handle,
        // 全屏按钮常驻：不区分横屏/竖屏视频，短剧也能一键转横屏。
        onFullscreen: () => unawaited(
          AppDevice.setPlayerOrientation(PlayerOrientation.lockedLandscape),
        ),
        onMiniWindow: mini,
      ),
      FormFactor.television => TelevisionPlayerPage(handle: widget.handle),
    };
  }

  Widget _padPage(BuildContext context, VoidCallback? mini) {
    final size = MediaQuery.sizeOf(context);
    if (_padFullscreen.value || size.width > size.height) {
      return PlayerPage(
        store: widget.store,
        handle: widget.handle,
        padFullscreen: _padFullscreen,
        onMiniWindow: mini,
      );
    }
    final portraitStyle = _portraitStyleForWide;
    return _wideVideo && !portraitStyle
        ? LandscapePlayerPage(
            store: widget.store,
            handle: widget.handle,
            onFullscreen: () => _padFullscreen.value = true,
            onMiniWindow: mini,
          )
        : PortraitPlayerPage(
            store: widget.store,
            handle: widget.handle,
            // 全屏按钮常驻，短剧同样可一键横屏。
            onFullscreen: () => _padFullscreen.value = true,
            onMiniWindow: mini,
          );
  }
}
