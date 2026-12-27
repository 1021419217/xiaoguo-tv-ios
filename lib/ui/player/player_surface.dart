import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../../app_device.dart';
import '../../diary_service.dart';
import '../../models.dart';
import '../../playback_preferences.dart';
import '../../playback_session.dart';
import '../app_scope.dart';
import '../../source_account.dart';
import '../settings/source_account_view.dart';
import '../theme/motion.dart';
import '../widgets/loading_halo.dart';
import '../widgets/contained_slider.dart';
import '../widgets/motion/motion_widgets.dart';
import 'cast_page.dart';
import 'fade_presence.dart';
import 'playback_handle.dart';
import 'playback_sheets.dart';
import 'player_status.dart';
import 'skip_settings.dart';
import 'player_video.dart';
import 'swipe_controls.dart';
import '../../haptics.dart';
import '../widgets/app_snack_bar.dart';
import '../theme/app_theme.dart';

String formatClock(Duration value) {
  final seconds = value.inSeconds;
  String two(int number) => number.toString().padLeft(2, '0');
  final clock = '${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
  return seconds >= 3600 ? '${seconds ~/ 3600}:$clock' : clock;
}

enum _Popup { quality, speed, fit, sleep, volume, skip }

class PlayerSurface extends StatefulWidget {
  const PlayerSurface({
    super.key,
    required this.handle,
    required this.hint,
    this.touch = false,
    required this.fullscreen,
    required this.wide,
    required this.onFullscreen,
    required this.onWide,
    this.onMiniWindow,
    required this.onSurface,
  });
  final PlaybackHandle handle;
  final ValueListenable<String> hint;
  final bool touch;
  final bool fullscreen;
  final bool wide;
  final VoidCallback onFullscreen;
  final VoidCallback onWide;
  final VoidCallback? onMiniWindow;
  final VoidCallback onSurface;

  @override
  State<PlayerSurface> createState() => _PlayerSurfaceState();
}

class _PlayerSurfaceState extends State<PlayerSurface> {
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final _links = {for (final popup in _Popup.values) popup: LayerLink()};
  Timer? _hideTimer;
  Timer? _pointerTimer;
  Timer? _closeTimer;
  Timer? _tapTimer;
  Timer? _streakTimer;
  int _streak = 0;
  int _streakTaps = 0;
  bool _holding = false;
  bool _visible = true;
  bool _overBar = false;
  bool _pointer = false;
  _Popup? _popup;
  double? _seekValue;
  double? _seekTarget;
  Timer? _seekTimer;
  Player? _bound;

  PlaybackSession get _session => widget.handle.session;

  void _endSeek() {
    _seekTimer?.cancel();
    _seekTarget = null;
    _seekValue = null;
  }

  @override
  void initState() {
    super.initState();
    _session.addListener(_bind);
    _bind();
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
        if (_controlsVisible) _refresh();
      }),
    );
    _subscriptions.add(
      stream.buffer.listen((_) {
        if (_controlsVisible) _refresh();
      }),
    );
    for (final changes in [stream.duration, stream.buffering, stream.volume]) {
      _subscriptions.add(changes.listen((_) => _refresh()));
    }
    _subscriptions.add(
      stream.playing.listen((playing) {
        if (playing) _scheduleHide();
        _refresh();
      }),
    );
  }

  @override
  void dispose() {
    _session.removeListener(_bind);
    _hideTimer?.cancel();
    _pointerTimer?.cancel();
    _closeTimer?.cancel();
    _seekTimer?.cancel();
    _tapTimer?.cancel();
    _streakTimer?.cancel();
    if (_holding) _session.endBoost();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// 电脑端「不隐藏播控」开启时播控栏恒显（设置 › 播放 › 不隐藏播控）。
  bool get _keepControls => _session.store.playbackPreferences.keepControls;

  bool get _controlsVisible =>
      _keepControls ||
      _visible ||
      _session.paused ||
      _session.stalled ||
      !_session.ready;

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_keepControls) return;
    _hideTimer = Timer(Duration(milliseconds: widget.touch ? 3000 : 500), () {
      final state = _session.player.state;
      if (!mounted ||
          _overBar ||
          _popup != null ||
          _seekValue != null ||
          !state.playing ||
          state.buffering ||
          _session.boosting) {
        return;
      }
      setState(() => _visible = false);
    });
  }

  void _movePointer() {
    if (!_pointer) setState(() => _pointer = true);
    _pointerTimer?.cancel();
    _pointerTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _pointer = false);
    });
  }

  void _show() {
    if (!mounted) return;
    if (!_visible) setState(() => _visible = true);
    _scheduleHide();
  }

  void _open(_Popup popup) {
    _closeTimer?.cancel();
    if (_popup != popup) setState(() => _popup = popup);
    _show();
  }

  void _closeLater() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 200), _close);
  }

  void _close() {
    _closeTimer?.cancel();
    if (!mounted || _popup == null) return;
    setState(() => _popup = null);
    _scheduleHide();
  }

  void _toggleControls() {
    if (_keepControls) {
      _show();
      return;
    }
    if (_visible && !_session.paused && _session.ready && !_session.stalled) {
      _hideTimer?.cancel();
      setState(() => _visible = false);
    } else {
      _show();
    }
  }

  void _tapUp(TapUpDetails details, double width) {
    widget.onSurface();
    final x = details.localPosition.dx;
    final side = !_session.store.playbackPreferences.doubleTapSeek
        ? 0
        : x < width / 4
        ? -1
        : x > width * 3 / 4
        ? 1
        : 0;
    if (_streak != 0) {
      if (side == _streak.sign) return _streakTap(side);
      setState(_commitStreak);
    }
    if (_tapTimer?.isActive ?? false) {
      _tapTimer!.cancel();
      // 中间双击不再暂停：暂停只走画面中央的按钮，
      // 与手机端一致，避免连点画面误停。
      if (side != 0) _startStreak(side);
      return;
    }
    _tapTimer = Timer(const Duration(milliseconds: 300), _toggleControls);
  }

  void _startStreak(int side) {
    final duration = _session.player.state.duration;
    if (!_session.ready || duration <= Duration.zero) return;
    _streak = side;
    _streakTaps = 0;
    unawaited(
      Haptics.playerTick(_session.store.playbackPreferences.swipeSeekHaptic),
    );
    _armStreak();
  }

  void _streakTap(int side) {
    _streakTaps++;
    if (_streakTaps.isEven) {
      _streak += side;
      unawaited(
        Haptics.playerTick(_session.store.playbackPreferences.swipeSeekHaptic),
      );
    }
    _armStreak();
  }

  void _armStreak() {
    _streakTimer?.cancel();
    _streakTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(_commitStreak);
    });
    setState(() {});
  }

  void _commitStreak() {
    _streakTimer?.cancel();
    final steps = _streak;
    _streak = 0;
    final state = _session.player.state;
    if (steps == 0 || !_session.ready || state.duration <= Duration.zero) {
      return;
    }
    final target = (state.position.inMilliseconds + steps * 10000).clamp(
      0,
      state.duration.inMilliseconds,
    );
    unawaited(_session.seekTo(Duration(milliseconds: target)));
  }

  void _pressStart() {
    if (!_session.ready) return;
    _session.holdBoost();
    unawaited(
      Haptics.playerTick(_session.store.playbackPreferences.swipeSeekHaptic),
    );
    _holding = true;
  }

  void _pressEnd() {
    if (!_holding) return;
    _holding = false;
    _session.endBoost();
  }

  Future<void> _change(Future<void> Function() change) async {
    _close();
    widget.onSurface();
    try {
      await change();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(appSnackBar(context, content: Text('播放偏好未能保存，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      final state = _session.player.state;
      final visible = _controlsVisible;
      final popup = visible ? _popup : null;
      return MouseRegion(
        onHover: (_) => _movePointer(),
        cursor: visible || _pointer
            ? MouseCursor.defer
            : SystemMouseCursors.none,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PlayerVideo(
              key: ValueKey(_session.player),
              handle: widget.handle,
              player: _session.player,
              fit: _session.videoFit,
            ),
            if (widget.touch)
              SwipeControls(
                session: _session,
                enabled: widget.fullscreen,
                levels: _session.store.playbackPreferences.swipeLevels,
                episodes: _session.store.playbackPreferences.swipeEpisodes,
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _tapUp(details, constraints.maxWidth),
                    onLongPressStart: (_) => _pressStart(),
                    onLongPressEnd: (_) => _pressEnd(),
                    onLongPressCancel: _pressEnd,
                  ),
                ),
              )
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  widget.onSurface();
                  _session.togglePlayback();
                },
                onDoubleTap: widget.onFullscreen,
              ),
            FadePresence(
              duration: Motion.medium,
              child: _session.ready && _session.stalled
                  ? const IgnorePointer(
                      child: Center(child: LoadingHalo(size: 48, glow: false)),
                    )
                  : null,
            ),
            _pausedMark(_session.ready && _session.paused),
            FadePresence(
              scaleFrom: .9,
              child: _streak != 0 ? _streakBadge() : null,
            ),
            IgnorePointer(
              ignoring: !visible,
              child: ExcludeFocus(
                excluding: !visible,
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: state.playing
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  child: Listener(
                    onPointerDown: widget.touch ? (_) => _scheduleHide() : null,
                    child: _controls(context),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 80,
              child: MouseRegion(
                hitTestBehavior: HitTestBehavior.translucent,
                onEnter: (_) => _overBar = true,
                onHover: (_) => _show(),
                onExit: (_) {
                  _overBar = false;
                  _scheduleHide();
                },
              ),
            ),
            if (popup != null && widget.touch)
              GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close),
            if (popup != null)
              Positioned(
                left: 0,
                top: 0,
                child: CompositedTransformFollower(
                  link: _links[popup]!,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.topCenter,
                  followerAnchor: popup == _Popup.skip
                      ? Alignment.bottomRight
                      : Alignment.bottomCenter,
                  offset: const Offset(0, -6),
                  child: MouseRegion(
                    onEnter: (_) => _closeTimer?.cancel(),
                    onExit: (_) => _closeLater(),
                    child: _PopupEnter(
                      key: ValueKey(popup),
                      child: _popupBody(context, popup),
                    ),
                  ),
                ),
              ),
            _hint(),
            if (_session.saveWarning case final warning?) _saveWarning(warning),
            FadePresence(
              duration: Motion.medium,
              child: _session.loading
                  ? PlaybackLoading(session: _session)
                  : null,
            ),
            FadePresence(
              duration: Motion.medium,
              child: switch (_session.error) {
                final error? => PlaybackFailure(
                  session: _session,
                  error: error,
                ),
                null => null,
              },
            ),
          ],
        ),
      );
    },
  );

  Widget _pausedMark(bool shown) => Positioned(
    right: 20,
    bottom: 92,
    child: IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: Motion.of(context, Motion.short),
        curve: shown ? Motion.enter : Motion.exit,
        child: AnimatedScale(
          scale: shown ? 1 : .8,
          duration: Motion.of(context, Motion.short),
          curve: shown ? Motion.enter : Motion.exit,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .4),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              size: 42,
              color: Colors.white.withValues(alpha: .9),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _streakBadge() {
    final forward = _streak > 0;
    return IgnorePointer(
      child: Align(
        alignment: Alignment(forward ? .75 : -.75, 0),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(
                forward
                    ? Icons.fast_forward_rounded
                    : Icons.fast_rewind_rounded,
                size: 20,
                color: Colors.white,
              ),
              Text(
                '${forward ? '快进' : '快退'} ${_streak.abs() * 10} 秒',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final state = _session.player.state;
    final duration = state.duration;
    final max = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final position = (_seekValue ?? state.position.inMilliseconds.toDouble())
        .clamp(0.0, max);
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        const IgnorePointer(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: double.infinity,
              height: 200,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xC7000000)],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 6,
          right: 6,
          bottom: 52,
          height: 28,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppTheme.playerInk(colors.brightness),
              thumbColor: AppTheme.playerInk(colors.brightness),
              inactiveTrackColor: Colors.white.withValues(alpha: .25),
              secondaryActiveTrackColor: Colors.white.withValues(alpha: .4),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: ContainedSlider(
              slider: Slider(
                value: position,
                max: max,
                secondaryTrackValue: state.buffer.inMilliseconds
                    .toDouble()
                    .clamp(0.0, max),
                semanticFormatterCallback: (value) =>
                    formatClock(Duration(milliseconds: value.round())),
                onChangeStart: _session.ready && duration > Duration.zero
                    ? (_) {
                        _hideTimer?.cancel();
                        _seekTimer?.cancel();
                        _seekTarget = null;
                      }
                    : null,
                onChanged: _session.ready && duration > Duration.zero
                    ? (value) => setState(() => _seekValue = value)
                    : null,
                onChangeEnd: (value) {
                  if (_session.ready && duration > Duration.zero) {
                    _seekTarget = value;
                    _seekTimer?.cancel();
                    _seekTimer = Timer(const Duration(seconds: 2), () {
                      if (mounted) setState(_endSeek);
                    });
                    unawaited(
                      _session.seekTo(Duration(milliseconds: value.round())),
                    );
                  } else {
                    setState(_endSeek);
                  }
                  _scheduleHide();
                },
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 10,
          height: 48,
          child: LayoutBuilder(
            builder: (context, constraints) =>
                _toolbar(context, position, constraints.maxWidth),
          ),
        ),
        if (widget.fullscreen &&
            (_session.preferences.showClock ||
                _session.preferences.showNetworkSpeed))
          Positioned(
            top: 12,
            right: 20,
            child: IgnorePointer(
              child: Row(
                spacing: 12,
                children: [
                  if (_session.preferences.showNetworkSpeed)
                    NetworkSpeedText(session: _session, style: _statusStyle),
                  if (_session.preferences.showClock)
                    const ClockText(style: _statusStyle),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static const _statusStyle = TextStyle(
    color: Colors.white,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
    shadows: [Shadow(color: Color(0x99000000), blurRadius: 3)],
  );

  static const _iconSlot = 48.0;

  static TextStyle _textButtonStyle(bool bold) => TextStyle(
    fontSize: 14,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
  );

  double _textWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble();
  }

  double _textSlot(String text, {bool bold = false}) {
    final width = _textWidth(text, _textButtonStyle(bold)) + 28;
    return width < 64 ? 64 : width;
  }

  Widget _toolbar(BuildContext context, double position, double width) {
    final colors = Theme.of(context).colorScheme;
    final state = _session.player.state;
    final playing = state.playing;
    final ready = _session.ready;
    final sleeping = _session.sleepAt != null || _session.sleepAtEpisodeEnd;
    final clock =
        '${formatClock(Duration(milliseconds: position.round()))} / ${formatClock(state.duration)}';
    final clockStyle = TextStyle(
      fontSize: 13,
      color: Colors.white.withValues(alpha: .86),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final speed = '${_session.speed}x';
    var room = width - _iconSlot * 4 - 8 - _textWidth(clock, clockStyle);
    bool fits(double slot) {
      if (room < slot) {
        room = 0;
        return false;
      }
      room -= slot;
      return true;
    }

    final showSpeed = fits(_textSlot(speed, bold: true));
    final showQuality = fits(_textSlot(_session.qualityLabel));
    final showWide = !widget.touch && !widget.fullscreen && fits(_iconSlot);
    final showDanmaku = _session.danmakuSupported && fits(_iconSlot + 4);
    final showVolume = !widget.touch && fits(_iconSlot);
    final showFit = fits(_iconSlot);
    final showSkip = fits(_iconSlot);
    final showMiniWindow = widget.onMiniWindow != null && fits(_iconSlot);
    final showSleep = fits(_iconSlot);
    final showCast = castSupported && fits(_iconSlot);
    return Row(
      children: [
        _icon(
          Icons.skip_previous_rounded,
          '上一集',
          _session.hasPrevious ? () => unawaited(_session.previous()) : null,
        ),
        _icon(
          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          playing ? '暂停' : '播放',
          ready ? _session.togglePlayback : null,
          size: 48,
          iconSize: 30,
        ),
        _icon(
          Icons.skip_next_rounded,
          '下一集',
          _session.hasNext ? () => unawaited(_session.next()) : null,
        ),
        const SizedBox(width: 8),
        Text(clock, maxLines: 1, style: clockStyle),
        if (showDanmaku) ...[
          const SizedBox(width: 4),
          _icon(
            _session.danmakuEnabled
                ? Icons.subtitles_rounded
                : Icons.subtitles_off_rounded,
            _session.danmakuEnabled ? '关闭弹幕' : '打开弹幕',
            () => _change(_session.toggleDanmaku),
            color: _session.danmakuEnabled ? AppTheme.playerInk(colors.brightness) : null,
          ),
        ],
        const Spacer(),
        if (showQuality)
          _popupTarget(
            _Popup.quality,
            _text(
              _session.qualityLabel,
              '清晰度',
              ready && !_session.local ? () => _open(_Popup.quality) : null,
            ),
          ),
        if (showSpeed)
          _popupTarget(
            _Popup.speed,
            _text(
              speed,
              '倍速',
              ready ? () => _open(_Popup.speed) : null,
              bold: true,
            ),
          ),
        if (showFit)
          _popupTarget(
            _Popup.fit,
            _icon(
              Icons.aspect_ratio_rounded,
              '画面比例 · ${_session.videoFit.label}',
              () => _open(_Popup.fit),
              color: _session.videoFit == VideoFit.auto ? null : AppTheme.playerInk(colors.brightness),
            ),
          ),
        if (showSkip)
          CompositedTransformTarget(
            link: _links[_Popup.skip]!,
            child: _icon(
              Icons.double_arrow_rounded,
              '跳过片头片尾 · ${skipRangeSummary(_session.skipRange)}',
              () => _open(_Popup.skip),
              color: _session.skipRange.enabled ? AppTheme.playerInk(colors.brightness) : null,
            ),
          ),
        if (showSleep)
          _popupTarget(
            _Popup.sleep,
            _icon(
              sleeping ? Icons.bedtime_rounded : Icons.bedtime_outlined,
              sleepTimerLabel(_session),
              () => _open(_Popup.sleep),
              color: sleeping ? AppTheme.playerInk(colors.brightness) : null,
            ),
          ),
        if (showVolume)
          _popupTarget(
            _Popup.volume,
            _icon(
              state.volume == 0
                  ? Icons.volume_off_rounded
                  : Icons.volume_up_rounded,
              state.volume == 0 ? '取消静音' : '静音',
              () => _session.toggleMute(),
            ),
          ),
        if (showMiniWindow)
          _icon(
            Icons.picture_in_picture_alt_rounded,
            '画中画',
            widget.onMiniWindow,
          ),
        if (showCast)
          _icon(Icons.cast_rounded, '投屏', () {
            _close();
            unawaited(startCast(context, _session));
          }),
        if (showWide)
          _icon(
            Icons.width_wide_rounded,
            widget.wide ? '退出宽屏' : '宽屏',
            widget.onWide,
            color: widget.wide ? AppTheme.playerInk(colors.brightness) : null,
          ),
        _icon(
          widget.fullscreen
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          widget.fullscreen ? '退出全屏' : '全屏',
          widget.onFullscreen,
        ),
      ],
    );
  }

  Widget _popupTarget(_Popup popup, Widget child) {
    final enabled = popup != _Popup.quality || !_session.local;
    return CompositedTransformTarget(
      link: _links[popup]!,
      child: MouseRegion(
        onEnter: enabled && _session.ready ? (_) => _open(popup) : null,
        onExit: (_) => _closeLater(),
        child: child,
      ),
    );
  }

  Widget _icon(
    IconData icon,
    String label,
    VoidCallback? onPressed, {
    double size = 44,
    double iconSize = 24,
    Color? color,
  }) => Semantics(
    label: label,
    button: true,
    excludeSemantics: true,
    child: _HoverScale(
      enabled: onPressed != null,
      child: IconButton(
        onPressed: onPressed,
        icon: ToggleIconSwitcher(child: Icon(icon, key: ValueKey(icon))),
        iconSize: iconSize,
        color: color ?? Colors.white,
        disabledColor: Colors.white.withValues(alpha: .36),
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          overlayColor: Colors.transparent,
        ),
      ),
    ),
  );

  Widget _text(
    String text,
    String label,
    VoidCallback? onPressed, {
    bool bold = false,
  }) => Semantics(
    label: label,
    button: true,
    child: _HoverScale(
      enabled: onPressed != null,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          fixedSize: const Size.fromHeight(40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white.withValues(alpha: .6),
          overlayColor: Colors.transparent,
          textStyle: _textButtonStyle(bold),
        ),
        child: Text(text),
      ),
    ),
  );

  Widget _popupBody(BuildContext context, _Popup popup) {
    if (popup == _Popup.skip) {
      return Material(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320, maxHeight: 360),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SkipSettingsPanel(
                session: _session,
                overlay: true,
                onFailure: () {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    appSnackBar(context, content: const Text('播放偏好未能保存，请重试')),
                  );
                },
              ),
            ),
          ),
        ),
      );
    }
    final body = switch (popup) {
      _Popup.volume => _volume(context),
      _Popup.speed => _options<double>(
        values: playbackSpeedOptions(_session.speed).reversed.toList(),
        selected: _session.speed,
        label: (value) => '${value}x',
        onSelected: (value) => _change(() => _session.setSpeed(value)),
      ),
      _Popup.quality => _options<int>(
        values: [..._session.qualities, 0],
        selected: _session.quality,
        label: (value) => value == 0 ? '自动' : '${value}P',
        onSelected: (value) => _change(() => _session.setQuality(value)),
      ),
      _Popup.fit => _options<VideoFit>(
        values: VideoFit.values,
        selected: _session.videoFit,
        label: (value) => value.label,
        onSelected: (value) => _change(() => _session.setVideoFit(value)),
      ),
      _Popup.sleep => _options<SleepChoice>(
        values: sleepChoices,
        selected: sleepChoices.firstWhere(
          (choice) => choice.selected(_session),
        ),
        label: (value) => value.label,
        onSelected: (value) => _change(() async => value.apply(_session)),
      ),
      _Popup.skip => const SizedBox.shrink(),
    };
    return Material(
      color: const Color(0xE0141414),
      borderRadius: BorderRadius.circular(12),
      child: Padding(padding: const EdgeInsets.all(6), child: body),
    );
  }

  Widget _options<T>({
    required List<T> values,
    required T selected,
    required String Function(T) label,
    required void Function(T) onSelected,
  }) {
    final colors = Theme.of(context).colorScheme;
    return IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final value in values)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: Colors.white.withValues(alpha: .14),
              onTap: () => onSelected(value),
              child: Container(
                height: 36,
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                child: Text(
                  label(value),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: value == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: value == selected ? AppTheme.playerInk(colors.brightness) : Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _volume(BuildContext context) {
    final volume = _session.player.state.volume.clamp(0.0, 100.0);
    return SizedBox(
      width: 44,
      height: 156,
      child: Column(
        children: [
          Text(
            '${volume.round()}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: -1,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: Colors.white,
                  thumbColor: Colors.white,
                  inactiveTrackColor: Colors.white.withValues(alpha: .25),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 12,
                  ),
                ),
                child: ContainedSlider(
                  slider: Slider(
                    value: volume,
                    max: 100,
                    semanticFormatterCallback: (value) =>
                        '音量 ${value.round()}%',
                    onChanged: _session.setVolume,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hint() => ValueListenableBuilder(
    valueListenable: widget.hint,
    builder: (context, hint, _) {
      final boosting = _session.boosting;
      final text = boosting ? '倍速播放中' : hint;
      return FadePresence(
        child: text.isEmpty
            ? null
            : IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -.5),
                  child: AnimatedContainer(
                    duration: Motion.of(context, Motion.medium),
                    curve: Motion.standard,
                    padding: boosting
                        ? const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          )
                        : const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(
                        alpha: boosting ? .6 : .72,
                      ),
                      borderRadius: BorderRadius.circular(boosting ? 10 : 12),
                    ),
                    child: Text(
                      text,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: boosting ? 13 : 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
      );
    },
  );

  Widget _saveWarning(String warning) => Positioned(
    top: 12,
    left: 12,
    right: 12,
    child: Align(
      alignment: Alignment.topCenter,
      child: Material(
        color: const Color(0xE6322424),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  warning,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: _session.saveProgress,
                child: const Text('重试保存'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class PlaybackProgressBuilder extends StatefulWidget {
  const PlaybackProgressBuilder({
    super.key,
    required this.player,
    required this.builder,
    this.active = true,
    this.listenBuffer = true,
    this.minInterval = Duration.zero,
  });
  final Player player;
  final WidgetBuilder builder;
  final bool active;
  final bool listenBuffer;
  final Duration minInterval;

  @override
  State<PlaybackProgressBuilder> createState() =>
      _PlaybackProgressBuilderState();
}

class _PlaybackProgressBuilderState extends State<PlaybackProgressBuilder> {
  final List<StreamSubscription<Duration>> _subscriptions = [];
  final Stopwatch _throttle = Stopwatch();

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(PlaybackProgressBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.player, widget.player) ||
        oldWidget.active != widget.active ||
        oldWidget.listenBuffer != widget.listenBuffer ||
        oldWidget.minInterval != widget.minInterval) {
      _listen();
    }
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _listen() {
    _cancel();
    if (!widget.active) return;
    final stream = widget.player.stream;
    final streams = [stream.position, if (widget.listenBuffer) stream.buffer];
    for (final changes in streams) {
      _subscriptions.add(changes.listen(_onProgress));
    }
  }

  void _onProgress(Duration _) {
    if (!mounted) return;
    final interval = widget.minInterval;
    if (interval > Duration.zero) {
      if (_throttle.isRunning && _throttle.elapsed < interval) return;
      _throttle
        ..reset()
        ..start();
    }
    setState(() {});
  }

  void _cancel() {
    _throttle
      ..stop()
      ..reset();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

class PlaybackLoading extends StatelessWidget {
  const PlaybackLoading({super.key, required this.session});
  final PlaybackSession session;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black.withValues(alpha: .78),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 加载圈也统一成中央键同款光晕，避免切集时冒出一个系统白色小圈，
          // 和播放中缓冲的大圈样式打架。
          const LoadingHalo(size: 56, glow: false),
          const SizedBox(height: 16),
          Text(
            session.loadingMessage,
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
        ],
      ),
    ),
  );
}

class PlaybackFailure extends StatefulWidget {
  const PlaybackFailure({
    super.key,
    required this.session,
    required this.error,
    this.retryFocus,
  });
  final PlaybackSession session;
  final String error;
  final FocusNode? retryFocus;

  @override
  State<PlaybackFailure> createState() => _PlaybackFailureState();
}

class _PlaybackFailureState extends State<PlaybackFailure> {
  bool _verifying = false;
  bool _repairing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_autoRepair());
    });
  }

  /// 已有通行 cookie 时，把登记过的失败页面用验证过的 WebView 重抓一次再重试。
  /// 解决「验证后换了别的片/集，新 URL 没进过缓存」的情况：这类 URL 会被
  /// host 层自动登记，这里负责消费掉，用户不必再点一次「去验证」。
  static DateTime? _lastRepair;

  Future<void> _autoRepair() async {
    if (_repairing) return;
    final now = DateTime.now();
    if (_lastRepair != null &&
        now.difference(_lastRepair!) < const Duration(seconds: 8)) {
      return;
    }
    _lastRepair = now;
    final repository = AppScope.of(context).repository;
    final drama = widget.session.detail.drama;
    final source = SourceSite.byId(
      drama.source.isNotEmpty ? drama.source : drama.sourceId,
    );
    final host = Uri.tryParse(verifyBaseUrl(source, widget.error))?.host ?? '';
    // 还没验证过就别抓：那时抓到的是 Cloudflare 挑战页，写进缓存反而让
    // 后续解析一直读到坏页面。留给用户点「去验证」。
    if (host.isEmpty || !await repository.challengeReady(host)) return;
    // 只读队列：不能把「去验证」要用的 URL 取走，否则人工验证后无页可抓。
    final pending = await repository.peekPendingWebPages();
    if (pending.isEmpty) return;
    DiaryService.add('[Play] 自动重抓 ${pending.length} 个页面');
    _repairing = true;
    try {
      var primed = 0;
      for (final url in pending) {
        final pageHost = Uri.tryParse(url)?.host ?? '';
        final html = await AppDevice.webFetch(url, pageHost);
        if (html == null || html.isEmpty) {
          DiaryService.add('[Play] 重抓失败：$url');
          continue;
        }
        final lower = html.toLowerCase();
        // 只认真挑战页强特征。challenge-platform 是 Cloudflare 在正常通过页
        // 尾部自动注入的脚本，不能当判据，否则正常页被判挑战、拒绝写缓存，
        // 每次都要重新验证（与 verify_repair.dart / native core 同口径）。
        final challenge = lower.contains('just a moment') ||
            lower.contains('cf-chl') ||
            lower.contains('challenge-form') ||
            lower.contains('challenge-running') ||
            lower.contains('challenge-stage') ||
            lower.contains('turnstile') ||
            lower.contains('checking your browser') ||
            lower.contains('verifying you are human') ||
            ((lower.contains('请稍候') || lower.contains('請稍候')) &&
                lower.contains('cf-'));
        DiaryService.add(
          '[Play] 重抓 ${html.length} 字符${challenge ? "（疑似挑战页）" : ""}：$url',
        );
        // 挑战页不写缓存：写进去会让后续解析一直读到坏内容，还触发无意义的重试。
        if (challenge) continue;
        if (await repository.setWebPage(url, html)) primed++;
      }
      DiaryService.add('[Play] 自动重抓完成 $primed/${pending.length}');
      if (primed > 0 && mounted) await widget.session.retry();
    } finally {
      _repairing = false;
    }
  }

  /// 播放环节的站点验证入口，逻辑与「发现」页的验证同源。
  ///
  /// 背景：取播放地址的接口常被 Cloudflare 挑战，而它在播放页只报
  /// 「站源未返回播放地址」，既不会自动弹验证、也没有手动入口，用户卡死。
  /// Go 的 HTTP 客户端指纹和真 WebKit 对不上，光有 cookie 重发仍会被拦，
  /// 必须用验证过的那台 WKWebView 把被挑战的页面重抓一遍注入页缓存，
  /// 模块重新取地址时命中缓存才能绕过 TLS 指纹这一关。
  Future<void> _verify() async {
    final session = widget.session;
    final drama = session.detail.drama;
    final source = SourceSite.byId(
      drama.source.isNotEmpty ? drama.source : drama.sourceId,
    );
    final baseUrl = verifyBaseUrl(source, widget.error);
    final host = Uri.tryParse(baseUrl)?.host ?? '';
    if (baseUrl.isEmpty || host.isEmpty || _verifying) return;
    setState(() => _verifying = true);
    final repository = AppScope.of(context).repository;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final solved = await AppDevice.solveChallenge(baseUrl, host);
      if (!mounted) return;
      if (solved == null) {
        messenger?.showSnackBar(
          appSnackBar(context, content: Text('没有拿到通行 cookie，可以再点一次「去验证」')),
        );
        return;
      }
      // 先取待抓队列，saveChallenge 会把它一起清空。
      final pending = await repository.pendingWebPages();
      final blocked = await repository.blockedUrl(host);
      final urls = [
        ...pending,
        if (blocked.isNotEmpty && !pending.contains(blocked)) blocked,
      ];
      await repository.saveChallenge(
        host,
        solved.cookie,
        userAgent: solved.userAgent,
      );
      if (!mounted) return;
      var primed = 0;
      for (final url in urls) {
        final pageHost = Uri.tryParse(url)?.host ?? host;
        final html = await AppDevice.webFetch(url, pageHost);
        if (html == null || html.isEmpty) continue;
        if (await repository.setWebPage(url, html)) primed++;
      }
      if (!mounted) return;
      if (primed > 0) {
        messenger?.showSnackBar(
          appSnackBar(context, content: Text('已载入 $primed 页，正在重试播放…')),
        );
      }
      await session.retry();
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final session = widget.session;
    final drama = session.detail.drama;
    final source = SourceSite.byId(
      drama.source.isNotEmpty ? drama.source : drama.sourceId,
    );
    // 只有真正的人机验证错误才给「去验证」入口：必须与详情页/发现页一致，
    // 先用 needsBrowserVerify 判断文案。否则像「视频源失效 HTTP 403」这种
    // 带 CDN 域名的失败也会被误判成要验证，把用户带进验证死循环。
    // 本地播放、非验证类错误一律不显示。
    final canVerify =
        !session.localFailure &&
        verifyBaseUrl(source, widget.error).isNotEmpty &&
        needsBrowserVerify(widget.error);
    // CDN 视频源失效（如 BunnyCDN「Domain suspended」/HTTP 403）不是验证问题，
    // 给一句能看懂的提示，别再让人去点没用的「去验证」。
    final errorText = widget.error;
    final sourceDead =
        errorText.contains('播放列表失败') ||
        errorText.contains('HTTP 403') ||
        errorText.contains('HTTP 404') ||
        errorText.toLowerCase().contains('domain suspended') ||
        errorText.contains('视频源');
    final message = canVerify
        ? '$errorText\n点「去验证」在应用内完成一次验证，通过后会自动重试。'
        : sourceDead
        ? '$errorText\n这个视频源暂时不可用，换个片子或稍后再试。'
        : errorText;
    return ColoredBox(
      color: Colors.black.withValues(alpha: .9),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.play_disabled_rounded,
                size: 48,
                color: AppTheme.playerInk(colors.brightness),
              ),
              const SizedBox(height: 16),
              const Text(
                '暂时无法播放',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .78),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (session.loginRequired &&
                      sourceAccountAvailable(session.detail.drama.source))
                    FilledButton(
                      focusNode: widget.retryFocus,
                      onPressed: () async {
                        if (await showSourceAccountLogin(
                              context,
                              source: session.detail.drama.source,
                            ) !=
                            null) {
                          await session.retry();
                        }
                      },
                      child: const Text('去登录'),
                    )
                  else
                    FilledButton(
                      focusNode: widget.retryFocus,
                      onPressed: session.retry,
                      child: Text(session.localFailure ? '重试本地播放' : '重试'),
                    ),
                  if (canVerify)
                    OutlinedButton.icon(
                      onPressed: _verifying ? null : _verify,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: .5),
                        ),
                      ),
                      icon: _verifying
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.verified_user_outlined, size: 16),
                      label: Text(_verifying ? '验证中…' : '去验证'),
                    ),
                  if (session.localFailure)
                    TextButton(
                      onPressed: session.switchOnline,
                      child: const Text('改为在线播放'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverScale extends StatefulWidget {
  const _HoverScale({required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  State<_HoverScale> createState() => _HoverScaleState();
}

class _HoverScaleState extends State<_HoverScale> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: AnimatedScale(
      scale: _hovered && widget.enabled ? 1.15 : 1,
      duration: const Duration(milliseconds: 120),
      child: widget.child,
    ),
  );
}

class _PopupEnter extends StatelessWidget {
  const _PopupEnter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.short);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Motion.enter,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(
          scale: .9 + .1 * t,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
      child: child,
    );
  }
}
