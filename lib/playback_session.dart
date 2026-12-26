import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'core_bridge.dart';
import 'danmaku_controller.dart';
import 'danmaku_style.dart';
import 'drama_skip_range.dart';
import 'diary_service.dart';
import 'local_store.dart';
import 'models.dart';
import 'playback_loader.dart';
import 'playback_preferences.dart';
import 'playback_preloader.dart';
import 'playback_recovery.dart';

Size? videoDisplaySize(VideoParams parameters) {
  final width = (parameters.dw ?? 0) > 0 ? parameters.dw! : parameters.w ?? 0;
  final height = (parameters.dh ?? 0) > 0 ? parameters.dh! : parameters.h ?? 0;
  if (width <= 0 || height <= 0) return null;
  final rotation = (parameters.rotate ?? 0) % 180;
  return rotation == 90
      ? Size(height.toDouble(), width.toDouble())
      : Size(width.toDouble(), height.toDouble());
}

String _diagnostic(Object error) {
  final text = error.toString().replaceAll(
    RegExp(r'[a-z]+://\S+', caseSensitive: false),
    '[地址]',
  );
  return text.length > 300 ? text.substring(0, 300) : text;
}

class PlaybackSession extends ChangeNotifier {
  PlaybackSession({
    required this.repository,
    required this.store,
    required this.detail,
    required this._player,
    this._standby,
    required int index,
    double position = 0,
    bool autoplay = true,
  }) : _engaged = autoplay,
       _index = index,
       _epoch = store.profileEpoch {
    final preferences = store.playbackPreferences;
    // 倍速跨集沿用：播放器内调整倍速会同步写回默认倍速，换集/下次打开保持一致。
    // 清晰度、画面比例等偏好也在这里读取。
    _speed = preferences.speed;
    _skipRange = store.dramaSkip(detail.drama.id);
    _quality = preferences.quality;
    _danmakuEnabled = preferences.danmaku;
    _videoFit = preferences.videoFit;
    _unmutedVolume = store.playerVolume.clamp(1.0, 100.0);
    unawaited(_player.setVolume(_unmutedVolume));
    _loader = PlaybackLoader(repository);
    _preloader = PlaybackPreloader(repository)..addListener(_prime);
    danmaku = DanmakuController(repository)
      ..setEnabled(_danmakuEnabled)
      ..setMerge(preferences.danmakuMerge)
      ..setBlockedWords(preferences.danmakuWords);
    store.addListener(_accessChanged);
    store.addListener(_syncBlockedWords);
    _bind();
    _saveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => saveProgress(quiet: true),
    );
    _healthTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_closed || !_acceptErrors || _loading || _error != null) return;
      final position = player.state.position;
      // 开场定位到记忆点后若迟迟没有进度，多半是中间分片定位失败。
      // 这种场景用 8 秒短超时快速降级（C），正常播放仍用 20 秒避免误判。
      final nearStart =
          _openedAt > 0 && position.inMilliseconds / 1000 < _openedAt + 3;
      if (_health.stalled(
        position: position,
        playing: player.state.playing && _playIntent,
        foreground: _foreground,
        now: DateTime.now(),
        timeout: nearStart ? PlaybackHealth.seekStallTimeout : null,
      )) {
        unawaited(_recover('position_stalled'));
      }
    });
    // 「记忆播放」关闭时，所有入口一律从头播：忽略上层传入的续播位置。
    // 这样详情、本地下载、投屏恢复的行为一致，也彻底不走 mpv 中间分片定位。
    final startAt = preferences.rememberProgress ? position : 0.0;
    unawaited(play(index, position: startAt, playWhenReady: autoplay));
  }

  void _bind() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    final size = videoDisplaySize(player.state.videoParams);
    if (size != null) _videoSize = size;
    _buffering(player.state.buffering);
    final stream = player.stream;
    _subscriptions.addAll([
      stream.error.listen(_playerError),
      stream.completed.listen(_completed),
      stream.position.listen((position) {
        // 【临时诊断】只记异常间隔与低频心跳，不刷屏
        final diagNow = DateTime.now();
        final diagGap = _diagLastPositionAt == null
            ? 0
            : diagNow.difference(_diagLastPositionAt!).inMilliseconds;
        _diagLastPositionAt = diagNow;
        if (diagGap >= 400) {
          DiaryService.add(
            '[Diag] position停顿恢复 gap=${diagGap}ms pos=${position.inMilliseconds} playing=${player.state.playing} buffering=${player.state.buffering} fg=$_foreground intent=$_playIntent',
          );
        } else if (_diagLastTickAt == null ||
            diagNow.difference(_diagLastTickAt!).inMilliseconds >= 2000) {
          _diagLastTickAt = diagNow;
          DiaryService.add(
            '[Diag] tick pos=${position.inMilliseconds} playing=${player.state.playing} buffering=${player.state.buffering}',
          );
        }
        if (!_closed && _openedIndex == _index && position > Duration.zero) {
          _painted = true;
          _resumePosition = position.inMilliseconds / 1000;
          // 进度真正往前走了（超过开场定位点 1 秒）才算定位成功，
          // 之后卡住就按「播放中途卡顿」处理，保留位置恢复。
          if (position.inMilliseconds / 1000 > _openedAt + 1) {
            _positionAdvanced = true;
          }
        }
        _guardAppliedIntro();
        _checkOutroSkip(position);
        _sync();
      }),
      stream.playing.listen((playing) {
        DiaryService.add('[Diag] playing事件=$playing pos=${player.state.position.inMilliseconds}');
        if (!playing) endBoost();
        _sync();
      }),
      stream.buffering.listen((buffering) {
        DiaryService.add('[Diag] buffering事件=$buffering pos=${player.state.position.inMilliseconds}');
        _buffering(buffering);
        _sync();
      }),
      for (final changes in [stream.duration, stream.buffer, stream.rate])
        changes.listen((_) => _sync()),
      stream.videoParams.listen((parameters) {
        final size = videoDisplaySize(parameters);
        if (size == null || _closed) return;
        _videoSize = size;
        _painted = true;
        _notify();
        unawaited(_logVideoOutput(parameters));
      }),
    ]);
  }

  String _videoOutput = '';

  Future<void> _logVideoOutput(VideoParams parameters) async {
    final platform = player.platform;
    if (parameters.pixelformat == null || platform is! NativePlayer) return;
    try {
      final values = [
        for (final name in [
          'hwdec-current',
          'current-vo',
          'video-codec',
          'container-fps',
        ])
          await platform.getProperty(name),
      ];
      final line =
          '[Video] decoder=${store.playbackPreferences.televisionDecoder.name} hwdec=${values[0]} vo=${values[1]} codec=${values[2]} fps=${values[3]} format=${parameters.pixelformat} hw_format=${parameters.hwPixelformat} size=${parameters.w}x${parameters.h}';
      if (_closed || line == _videoOutput) return;
      _videoOutput = line;
      DiaryService.add(line);
    } catch (_) {}
  }

  final AppRepository repository;
  final LocalStore store;
  DramaDetail detail;
  Player _player;
  Player? _standby;
  late final DanmakuController danmaku;
  late final PlaybackLoader _loader;
  late final PlaybackPreloader _preloader;
  final _recovery = PlaybackRecovery();
  final _health = PlaybackHealth();
  final int _epoch;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _saveTimer;
  Timer? _healthTimer;
  Timer? _errorTimer;
  Timer? _boostTimer;
  Timer? _stallTimer;
  Timer? _volumeTimer;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  int _sleepMinutes = 0;
  bool _sleepAtEpisodeEnd = false;
  bool _advancingSeason = false;
  Future<void> _operations = Future<void>.value();
  Future<void> _rates = Future<void>.value();
  int _index;
  int _openedIndex = -1;
  int _generation = 0;
  int _seekSequence = 0;
  bool _loading = true;
  bool _online = false;
  bool _localFailure = false;
  bool _loginRequired = false;
  bool _closed = false;
  bool _acceptErrors = false;
  bool _foreground = true;
  bool _playIntent = true;
  bool _pendingError = false;
  bool _boosting = false;
  bool _boostLocked = false;
  bool _engaged;
  bool _staleAudio = false;
  bool _stalled = false;
  // 【临时诊断】position 回调间隔追踪：只记「停顿 >400ms 后恢复」和 2 秒心跳，
  // 用来定位切后台回来的卡顿到底卡在 position 流、playing 状态还是 UI 渲染。
  DateTime? _diagLastPositionAt;
  DateTime? _diagLastTickAt;
  // 首帧是否已经出来（位置推进或有画面参数都算）。比 _positionAdvanced
  // （要求超过开场定位点 1 秒）早得多，用来及时收起起播光环。
  bool _painted = false;
  String _loadingMessage = '正在准备播放';
  String? _error;
  String? _saveWarning;
  String? _savedProgressKey;
  bool _savedQuietly = false;
  PlaybackPlan? _plan;
  PlaybackPlan? _standbyPlan;
  int _standbyIndex = -1;
  bool _standbyOpen = false;
  DateTime _standbyAt = DateTime(2000);
  double _openedAt = 0;
  double _speed = 1;
  int _quality = 0;
  bool _danmakuEnabled = true;
  Size? _videoSize;
  VideoFit _videoFit = VideoFit.auto;
  double _resumePosition = 0;
  // 本集是否真正吐出过播放进度。false 表示开场定位阶段就卡住，
  // 自动恢复时应从 0 播，避免反复用同一个记忆卡点定位（死循环）。
  bool _positionAdvanced = false;
  double _unmutedVolume = 100;
  DramaSkipRange _skipRange = DramaSkipRange.none;
  int _appliedIntroSeconds = 0;
  bool _outroArmed = false;
  bool _outroSkipped = false;

  Player get player => _player;

  Player? get standby => _standbyOpen ? _standby : null;
  int get standbyIndex => _standbyOpen ? _standbyIndex : -1;
  int get index => _index;
  Episode get episode => detail.episodes[_index];
  bool get loading => _loading;
  String get loadingMessage => _loadingMessage;
  String? get error => _error;
  bool get localFailure => _localFailure;
  bool get loginRequired => _loginRequired;
  String? get saveWarning => _saveWarning;
  bool get ready => !_loading && _error == null;

  bool get stalled => _stalled;

  /// 播放位置真正推进过（已经出过画面）。
  /// `ready` 只表示「没有 loading、没有错误」，它成立时首帧往往还没出来，
  /// 那一瞬间中央键会按「正常播放」渲染成大圈 + 暂停图标，看着就像
  /// 「小圈闪一下变大圈」。起播阶段应该用这个来判断「真的播起来了没有」。
  bool get started => _positionAdvanced;

  /// 已经出过画面（首帧渲染）。[started] 要等位置超过开场定位点 1 秒才成立，
  /// 那时候画面早就出来了，光环还会多转 1~2 秒——收起光环要用这个。
  bool get painted => _painted;

  bool get paused => !_playIntent;
  bool get boosting => _boosting;
  bool get boostLocked => _boostLocked;
  Size? get videoSize => _videoSize;
  double get aspectRatio => switch (_videoSize) {
    final size? => size.width / size.height,
    null => 9 / 16,
  };
  bool get aspectKnown => _videoSize != null;
  VideoFit get videoFit => _videoFit;
  double get speed => _speed;
  DramaSkipRange get skipRange => _skipRange;
  DateTime? get sleepAt => _sleepAt;
  int get sleepMinutes => _sleepMinutes;
  bool get sleepAtEpisodeEnd => _sleepAtEpisodeEnd;
  int get quality => _quality;
  bool get local => _plan?.local == true;
  List<int> get qualities => _plan?.qualities ?? const [];
  // 弹幕功能已按用户要求整体移除：恒为 false，播放器内所有弹幕开关入口随之隐藏。
  bool get danmakuSupported => false;
  bool get danmakuEnabled => _danmakuEnabled;
  PlaybackPreferences get preferences => _preferences;
  DanmakuStyle get danmakuStyle => DanmakuStyle.of(store.playbackPreferences);
  bool get hasPrevious => _index > 0;
  bool get hasNext => _index + 1 < detail.episodes.length;
  String get qualityLabel {
    final plan = _plan;
    if (plan != null && plan.local) {
      return plan.quality > 0 ? '本地 ${plan.quality}P' : '本地';
    }
    if (_quality > 0) return '${_quality}P';
    return plan != null && plan.quality > 0 ? '自动（${plan.quality}P）' : '自动';
  }

  double get currentPosition =>
      _openedIndex == _index && player.state.position > Duration.zero
      ? player.state.position.inMilliseconds / 1000
      : _resumePosition;

  bool get _usable => !_closed && store.profileEpoch == _epoch;
  bool _current(int ticket) => _usable && ticket == _generation;

  PlaybackPreferences get _preferences => store.playbackPreferences.copyWith(
    // 倍速与清晰度/弹幕/画面比例一起回写，实现换集沿用当前倍速。
    speed: _speed,
    quality: _quality,
    danmaku: _danmakuEnabled,
    videoFit: _videoFit,
  );

  double get _rate => _boosting ? store.playbackPreferences.boostSpeed : _speed;

  void _buffering(bool buffering) {
    _stallTimer?.cancel();
    if (buffering) {
      _stallTimer = Timer(const Duration(milliseconds: 500), () {
        if (_closed || !player.state.buffering) return;
        _stalled = true;
        _notify();
      });
    } else if (_stalled) {
      _stalled = false;
      _notify();
    }
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void _accessChanged() {
    if (_closed) return;
    if (store.profileEpoch != _epoch || store.locked) {
      _preloader.clear();
      _dropStandby();
      _playIntent = false;
      endBoost();
      unawaited(player.pause());
    }
    if (store.profileEpoch != _epoch ||
        store.locked ||
        !store.allowsSource(detail.drama.source)) {
      danmaku.setPlan(null);
    }
  }

  void _syncBlockedWords() {
    if (_closed) return;
    danmaku.setBlockedWords(store.playbackPreferences.danmakuWords);
  }

  void _sync() {
    _syncDanmaku();
    _syncPreload();
  }

  void _syncDanmaku() {
    if (_closed) return;
    final state = player.state;
    danmaku.update(
      position: state.position,
      duration: state.duration,
      speed: state.rate,
      playing: state.playing && _playIntent && !state.completed,
      buffering: state.buffering,
      foreground: _foreground,
      available:
          ready &&
          _openedIndex == _index &&
          _usable &&
          !store.locked &&
          store.allowsSource(detail.drama.source),
    );
  }

  void _syncPreload() {
    if (_closed) return;
    if (!store.playbackPreferences.preload) {
      _preloader.clear();
      return;
    }
    if (!_foreground ||
        _plan?.local == true ||
        !ready ||
        _openedIndex != _index ||
        !_usable ||
        !_engaged ||
        store.locked ||
        !hasNext) {
      _preloader.clear();
      return;
    }
    final state = player.state;
    final duration = state.duration.inMilliseconds;
    final position = state.position.inMilliseconds;
    final ahead = state.buffer.inMilliseconds - position;
    if (_standby != null) {
      if (_standbyOpen &&
          DateTime.now().difference(_standbyAt) > const Duration(minutes: 8)) {
        _dropStandby();
      }
      if (_standbyIndex >= 0 || duration <= 0 || ahead < 3000) return;
    } else {
      if (!state.playing || state.buffering || !_playIntent) {
        _preloader.pause();
        return;
      }
      if (duration <= 0 ||
          position < 2000 ||
          (position < duration ~/ 2 && duration - position > 45000) ||
          ahead < 5000) {
        return;
      }
    }
    _preloader.prepare(
      detail.drama,
      detail.episodes[_index + 1],
      quality: _quality,
      online: _online,
    );
  }

  void _playerError(String error) {
    if (_closed || !_acceptErrors || error.trim().isEmpty) return;
    DiaryService.add('[Play] 播放器报错：${_diagnostic(error)}');
    _queueRecovery('player_error');
  }

  void _completed(bool completed) {
    if (!completed || _loading || _closed || !_acceptErrors || _error != null) {
      return;
    }
    final duration = player.state.duration;
    final position = player.state.position;
    if (duration <= Duration.zero
        ? position <= Duration.zero
        : position < duration - const Duration(seconds: 2)) {
      _queueRecovery('early_completion');
    } else if (_foreground &&
        store.playbackPreferences.autoAdvance &&
        hasNext &&
        !_sleepAtEpisodeEnd) {
      unawaited(play(_index + 1));
    } else if (_foreground &&
        store.playbackPreferences.autoAdvance &&
        !_sleepAtEpisodeEnd &&
        detail.nextSeason != null) {
      unawaited(_playNextSeason());
    } else {
      final sleeping = _sleepAtEpisodeEnd;
      if (sleeping) _clearSleep();
      _stop();
      if (sleeping) _notify();
    }
  }

  void _stop() {
    _playIntent = false;
    endBoost();
    unawaited(player.pause());
    unawaited(saveProgress());
  }

  void _resetSkipEpisodeState() {
    _appliedIntroSeconds = 0;
    _outroArmed = false;
    _outroSkipped = false;
  }

  void _syncOutroStateAfterRangeChange() {
    final trigger = outroTriggerSeconds(
      introSeconds: _skipRange.introSeconds,
      outroSeconds: _skipRange.outroSeconds,
      durationSeconds: player.state.duration.inSeconds,
    );
    if (trigger == null) {
      _outroArmed = false;
      _outroSkipped = false;
    } else if (currentPosition < trigger - 1) {
      _outroArmed = true;
      _outroSkipped = false;
    } else {
      _outroArmed = false;
    }
  }

  /// 片头过长导致本集几乎没有正片时，回到片头正常播放，避免整集被跳过。
  void _guardAppliedIntro() {
    if (_closed ||
        !ready ||
        _openedIndex != _index ||
        _appliedIntroSeconds <= 0) {
      return;
    }
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;
    if (duration.inSeconds <=
        _appliedIntroSeconds + dramaSkipIntroTailGuardSeconds) {
      _appliedIntroSeconds = 0;
      unawaited(seekTo(Duration.zero));
    }
  }

  void _checkOutroSkip(Duration position) {
    if (_closed ||
        !ready ||
        _openedIndex != _index ||
        !_playIntent ||
        player.state.buffering ||
        player.state.completed ||
        _outroSkipped ||
        _skipRange.outroSeconds <= 0) {
      return;
    }
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;
    final trigger = outroTriggerSeconds(
      introSeconds: _skipRange.introSeconds,
      outroSeconds: _skipRange.outroSeconds,
      durationSeconds: duration.inSeconds,
    );
    if (trigger == null) return;
    final posSec = position.inMilliseconds / 1000.0;
    if (posSec < trigger - 1) {
      _outroArmed = true;
      return;
    }
    if (!_outroArmed || posSec < trigger) return;
    _outroSkipped = true;
    if (!_foreground ||
        !store.playbackPreferences.autoAdvance ||
        _sleepAtEpisodeEnd ||
        (!hasNext && detail.nextSeason == null)) {
      return;
    }
    if (hasNext) {
      unawaited(play(_index + 1));
    } else {
      unawaited(_playNextSeason());
    }
  }

  int captureIntroSeconds() =>
      player.state.position.inSeconds.clamp(0, dramaSkipMaxSeconds);

  int? captureOutroSeconds() {
    final duration = player.state.duration;
    if (duration <= Duration.zero) return null;
    return (duration - player.state.position).inSeconds
        .clamp(0, dramaSkipMaxSeconds);
  }

  Future<void> setSkipRange(DramaSkipRange next) async {
    if (!_usable) throw StateError('当前用户已变更，请重试');
    final normalized = next.normalized();
    if (normalized == _skipRange) return;
    final previous = _skipRange;
    _skipRange = normalized;
    _syncOutroStateAfterRangeChange();
    _notify();
    try {
      await store.setDramaSkip(detail.drama.id, normalized);
      if (!_usable) throw StateError('当前用户已变更，请重试');
    } catch (_) {
      if (_usable && _skipRange == normalized) {
        _skipRange = previous;
        _syncOutroStateAfterRangeChange();
        _notify();
      }
      rethrow;
    }
  }

  Future<void> setIntroSeconds(int seconds) =>
      setSkipRange(_skipRange.copyWith(introSeconds: seconds));

  Future<void> setOutroSeconds(int seconds) =>
      setSkipRange(_skipRange.copyWith(outroSeconds: seconds));

  Future<void> clearSkipRange() => setSkipRange(DramaSkipRange.none);

  void syncSeasons(List<DramaSeason> seasons) {
    if (_closed ||
        seasons.isEmpty ||
        identical(seasons, detail.seasons) ||
        !seasons.any((season) => season.drama.id == detail.drama.id)) {
      return;
    }
    detail = DramaDetail(
      detail.drama,
      detail.episodes,
      warning: detail.warning,
      seasons: seasons,
    );
  }

  Future<bool> playSeason(DramaSeason season) async {
    if (season.drama.id == detail.drama.id) return true;
    if (_advancingSeason || !_usable) return false;
    _advancingSeason = true;
    final ticket = _generation;
    _dropStandby();
    _preloader.clear();
    _notify();
    try {
      await saveProgress();
      final next = await repository.detail(season.drama);
      if (!_current(ticket) || !_foreground) return false;
      if (next.episodes.isEmpty) {
        throw AppFailure('${season.label}暂时没有可播放的分集');
      }
      final watch = store.watched(season.drama.id);
      var index = 0;
      if (watch != null) {
        final at = next.episodes.indexWhere(
          (episode) => episode.number == watch.episode,
        );
        if (at >= 0) index = at;
      }
      final position =
          watch != null &&
              !watch.finished &&
              watch.episode == next.episodes[index].number
          ? watch.position
          : 0.0;
      detail = DramaDetail(
        repository.catalogUpdates.current(season.drama).merge(next.drama),
        next.episodes,
        warning: next.warning,
        seasons: detail.seasons,
      );
      _openedIndex = -1;
      _index = index;
      _online = false;
      _notify();
      await play(index, position: position);
      return true;
    } catch (error) {
      DiaryService.add('[Play] 手动切换到${season.label}失败：${_diagnostic(error)}');
      if (_current(ticket)) _stop();
      _notify();
      return false;
    } finally {
      _advancingSeason = false;
    }
  }

  Future<void> _playNextSeason() async {
    final season = detail.nextSeason;
    if (_advancingSeason || season == null || !_usable) return;
    _advancingSeason = true;
    final ticket = _generation;
    DiaryService.add('[Play] 本季播完，切换到${season.label}');
    _dropStandby();
    _preloader.clear();
    try {
      await saveProgress();
      final next = await repository.detail(season.drama);
      if (!_current(ticket) || !_foreground) return;
      if (next.episodes.isEmpty) throw AppFailure('下一季暂时没有可播放的分集');
      detail = DramaDetail(
        repository.catalogUpdates.current(season.drama).merge(next.drama),
        next.episodes,
        warning: next.warning,
        seasons: detail.seasons,
      );
      _openedIndex = -1;
      _index = 0;
      _online = false;
      _notify();
      await play(0);
    } catch (error) {
      DiaryService.add('[Play] 切换下一季失败：${_diagnostic(error)}');
      if (_current(ticket)) _stop();
      _notify();
    } finally {
      _advancingSeason = false;
    }
  }

  void _clearSleep() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = null;
    _sleepMinutes = 0;
    _sleepAtEpisodeEnd = false;
  }

  void setSleepTimer({int minutes = 0, bool episodeEnd = false}) {
    if (_closed) return;
    _clearSleep();
    if (episodeEnd) {
      _sleepAtEpisodeEnd = true;
    } else if (minutes > 0) {
      final after = Duration(minutes: minutes);
      _sleepMinutes = minutes;
      _sleepAt = DateTime.now().add(after);
      _sleepTimer = Timer(after, () {
        _clearSleep();
        if (!_closed) _stop();
        _notify();
      });
    }
    _notify();
  }

  void _queueRecovery(String reason) {
    if (_closed || !_acceptErrors || _error != null) return;
    _pendingError = true;
    if (!_foreground || (_errorTimer?.isActive ?? false)) return;
    final ticket = _generation;
    final position = player.state.position;
    _errorTimer = Timer(const Duration(milliseconds: 900), () {
      if (!_current(ticket) || !_foreground || !_acceptErrors) return;
      _pendingError = false;
      final state = player.state;
      if (state.playing &&
          !state.buffering &&
          (state.width ?? 0) > 0 &&
          state.position > position + const Duration(milliseconds: 300)) {
        return;
      }
      unawaited(_recover(reason));
    });
  }

  Future<void> _recover(String reason) async {
    final current = _plan;
    if (_closed ||
        !_acceptErrors ||
        !_foreground ||
        current == null ||
        _error != null) {
      return;
    }
    _acceptErrors = false;
    danmaku.setPlan(null);
    _errorTimer?.cancel();
    _pendingError = false;
    // A 治本：开场定位从未真正推进过（_positionAdvanced=false），说明卡在
    // Media.start 的中间分片定位上。此时 currentPosition 会回退到记忆卡点，
    // 再用它恢复必然重复卡死。改为从 0 播，彻底打破死循环。
    final position = _positionAdvanced ? currentPosition : 0.0;
    if (!_positionAdvanced && position == 0.0) {
      DiaryService.add('[Play] 开场定位未成功，恢复改为从头播放');
    }
    final action = current.local
        ? PlaybackRecoveryAction.stop
        : _recovery.next(current);
    DiaryService.add(
      '[Play] 自动恢复 原因=$reason 处理=${action.name} 线路=${current.routeIndex + 1}/${current.routeCount}',
    );
    if (action != PlaybackRecoveryAction.stop) {
      await play(_index, position: position, recovery: action);
      return;
    }
    _resumePosition = position;
    final ticket = _generation;
    try {
      await _serialize(() async {
        if (!_current(ticket)) return;
        try {
          await saveProgress();
          _openedIndex = -1;
          await player.stop();
        } finally {
          await _release(current.session);
        }
      });
    } catch (_) {}
    if (!_current(ticket)) return;
    _loading = false;
    _localFailure = current.local;
    _loginRequired = false;
    final symptom = switch (reason) {
      'position_stalled' => '画面长时间没有进度',
      'early_completion' => '视频提前结束',
      'open_exception' => '视频打开失败',
      _ => '播放器报错',
    };
    _error = current.local
        ? '$symptom，本地视频没能播放。可重试或重新下载，也可以改为在线播放。'
        : '$symptom，自动恢复未成功。可重试、换一集或选择其他清晰度。';
    _notify();
  }

  Future<void> _release(String session) async {
    if (session.isEmpty) return;
    await repository.release(session).catchError((Object _) {});
  }

  Future<void> _serialize(Future<void> Function() operation) {
    final next = _operations.catchError((Object _) {}).then((_) => operation());
    _operations = next;
    return next;
  }

  /// 当前解码偏好对应的 mpv hwdec 值。_configure 首次起播和回前台恢复共用，
  /// 避免两处逻辑漂移。
  String? _targetHwdec() {
    return switch (store.playbackPreferences.televisionDecoder) {
      TelevisionDecoder.software => 'no',
      TelevisionDecoder.hardware when Platform.isAndroid => 'mediacodec-copy',
      // iOS 上「智能」也显式钉死 videotoolbox-copy，不让 mpv 自动选直出：
      // 诊断日志实测——直出 videotoolbox 的会话在切后台被系统回收，回前台
      // mpv 自动重选会退化成软解（hwdec 空 / yuv420p），软解重建要几秒，
      // 画面和进度条同步停住（音频独立先响）。videotoolbox-copy 把帧拷到
      // 内存、不依赖持久硬件 surface，实测回前台不卡。
      TelevisionDecoder.optimized when Platform.isIOS => 'videotoolbox-copy',
      TelevisionDecoder.hardware when Platform.isIOS || Platform.isMacOS =>
        'videotoolbox-copy',
      _ when Platform.isWindows => 'd3d11va-copy',
      _ when Platform.isAndroid => 'auto-safe',
      _ when Platform.isMacOS => 'auto-safe',
      _ => null,
    };
  }

  /// iOS 回前台点播放时补设 hwdec。
  ///
  /// 现场日志：首次起播 hwdec=videotoolbox-copy，但切后台回来 mpv 重新初始化
  /// 视频输出那一下把硬解偏好丢了，退化成软解（hwdec 空 / yuv420p），重建要
  /// 几百毫秒到几秒，这期间画面和进度条卡住、音频先响。_configure 只在开播放器
  /// 时下发一次，回前台不会重下，所以这里在 play 之前显式补一次。
  void _queueHwdecOnResume() {
    if (!Platform.isIOS || _closed) return;
    final hwdec = _targetHwdec();
    if (hwdec == null || hwdec == 'no') return;
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    // 先归零再设回目标，制造值变化强制 mpv 重新初始化解码器：切后台后
    // hwdec-current 会退化成软解，若用户属性仍是目标值，直接重设同值会被
    // mpv 当成 no-op 忽略。
    //
    // 关键：不 await。原生命令通道按顺序执行，这里先把两条 setProperty 入队，
    // 再由调用方立即 play()，保证 video-reconfig 时已是 copy；同时绝不阻塞
    // 点击响应——await 会制造异步窗口，让连续点击读到滞后的 playing 状态。
    unawaited(platform.setProperty('hwdec', 'no').catchError((Object _) {}));
    unawaited(platform.setProperty('hwdec', hwdec).catchError((Object _) {}));
    DiaryService.add('[Diag] 回前台补设 hwdec=$hwdec');
  }

  Future<void> _configure(Player target, PlaybackPlan plan) async {
    final platform = target.platform;
    if (platform is! NativePlayer) return;
    final hwdec = _targetHwdec();
    if (hwdec != null) await platform.setProperty('hwdec', hwdec);
    if (Platform.isAndroid) {
      await platform.setProperty('hwdec-codecs', 'all');
      await platform.setProperty('vd-lavc-skiploopfilter', 'nonkey');
      await platform.setProperty('vd-lavc-threads', '4');
      await platform.setProperty('vd-lavc-fast', 'yes');
      await platform.setProperty('video-sync', 'audio');
      await platform.setProperty('framedrop', 'vo');
    }
    await platform.setProperty(
      'demuxer-lavf-o',
      [
        'seg_max_retry=3',
        'strict=experimental',
        'allowed_extensions=ALL',
        'advanced_editlist=0',
        plan.local
            ? 'protocol_whitelist=[file,crypto,data]'
            : 'protocol_whitelist=[http,https,tcp,tls,crypto,data,file]',
        if (plan.decryptionKey.isNotEmpty)
          'decryption_key=${plan.decryptionKey}',
      ].join(','),
    );
    await platform.setProperty('network-timeout', '20');
    if (!plan.local &&
        (Uri.tryParse(plan.url)?.path.toLowerCase().endsWith('.m3u8') ?? false)) {
      await platform.setProperty('demuxer-readahead-secs', '30');
    }
  }

  Future<void> play(
    int index, {
    double position = 0,
    PlaybackRecoveryAction? recovery,
    bool playWhenReady = true,
    bool applyIntro = true,
  }) async {
    if (!_usable || index < 0 || index >= detail.episodes.length) return;
    // 倍速已在 setSpeed 时同步写回默认倍速，换集/换季直接沿用，不再重置。
    endBoost();
    _staleAudio = false;
    if (index != _index) _online = false;
    final skipIntro =
        applyIntro &&
        recovery == null &&
        position <= 0 &&
        _skipRange.introSeconds > 0;
    final introSeconds = skipIntro ? _skipRange.introSeconds : 0;
    final effectivePosition = skipIntro ? introSeconds.toDouble() : position;
    _resetSkipEpisodeState();
    _appliedIntroSeconds = introSeconds;
    if (recovery == null &&
        position == 0 &&
        introSeconds == 0 &&
        _standbyOpen &&
        _standbyIndex == index &&
        !_online) {
      return _swap(index, playWhenReady);
    }
    _dropStandby();
    final warmed = recovery == null
        ? _preloader.take(
            detail.drama,
            detail.episodes[index],
            quality: _quality,
            online: _online,
          )
        : null;
    _preloader.clear();
    final ticket = ++_generation;
    _seekSequence++;
    danmaku.setPlan(null);
    _acceptErrors = false;
    _pendingError = false;
    _errorTimer?.cancel();
    _health.reset();
    if (recovery == null) {
      _recovery.reset();
      _playIntent = playWhenReady;
    }
    _resumePosition = effectivePosition;
    _openedAt = effectivePosition;
    _positionAdvanced = false;
    _painted = false;
    _index = index;
    _loading = true;
    _error = null;
    _localFailure = false;
    _loginRequired = false;
    _loadingMessage = switch (recovery) {
      PlaybackRecoveryAction.alternative => '正在切换备用线路',
      PlaybackRecoveryAction.refresh => '正在重新获取播放地址',
      _ => '正在准备播放',
    };
    _notify();
    PlaybackPlan? prepared;
    PlaybackPlan? retained;
    var installed = false;
    try {
      await _serialize(() async {
        if (!_current(ticket)) return;
        await saveProgress();
        if (!_current(ticket)) return;
        _openedIndex = -1;
        await player.stop();
        final previous = _plan;
        _plan = null;
        if (recovery == PlaybackRecoveryAction.alternative) {
          retained = previous;
        } else if (previous != null) {
          await _release(previous.session);
        }
      });
      if (!_current(ticket)) return;
      prepared = retained != null
          ? await _loader.fallback(retained!)
          : warmed != null
          ? await _loader.use(warmed)
          : await _loader.load(
              detail.drama,
              detail.episodes[index],
              quality: _quality,
              online: _online,
            );
      if (prepared == null) return;
      final plan = prepared;
      await _serialize(() async {
        if (!_current(ticket)) {
          await _release(plan.session);
          return;
        }
        if (plan.url.isEmpty) throw AppFailure('站源未返回播放地址，请重试');
        await _configure(player, plan);
        await _limitCache(player, !_engaged);
        await _selectAudio(player, true);
        _plan = plan;
        installed = true;
        _acceptErrors = true;
        // B：先从 0 打开，让 mpv 解析完整 HLS 索引与分片边界，再 seek 到
        // 记忆位置。比 Media.start 在打开阶段直接定位中间分片稳定得多。
        await player.open(
          Media(plan.url, httpHeaders: plan.headers),
          play: _foreground && _playIntent,
        );
        if (!_current(ticket)) return;
        _openedIndex = index;
        _health.reset();
        await _setRate(_rate);
        if (!_current(ticket)) return;
        _loading = false;
        _notify();
        danmaku.setPlan(plan);
        _syncDanmaku();
        // 记忆续播 / 跳过片头：带超时的二次 seek；失败/超时就留在本集开头继续播。
        if (effectivePosition > 0 && !plan.local) {
          unawaited(_resumeSeek(effectivePosition, ticket));
        }
      });
    } catch (error) {
      if (_current(ticket)) {
        if (prepared != null && identical(_plan, prepared)) {
          _acceptErrors = true;
          _queueRecovery('open_exception');
        } else {
          if (prepared != null) await _release(prepared.session);
          if (_current(ticket)) {
            DiaryService.add('[Play] 无法播放：${_diagnostic(error)}');
            _loading = false;
            _localFailure = error is AppFailure && error.code == 'local_media';
            _loginRequired =
                error is AppFailure && error.code == 'source_login';
            _error = error is AppFailure ? error.message : '无法播放这一集，请重试或换一集。';
            _notify();
          }
        }
      } else if (prepared != null && !installed) {
        await _release(prepared.session);
      }
    } finally {
      if (warmed != null && !installed) await _release(warmed.session);
      if (retained != null) await _release(retained!.session);
    }
  }

  /// 记忆续播的二次定位：先从 0 播起来，等播放器拿到时长/缓冲后，
  /// 再 seek 到历史位置。这样避免 Media.start 在打开阶段定位中间分片的
  /// 长时间缓冲。任何一步失败或超时都放弃定位，留在本集开头继续播，
  /// 不再用同一个卡点反复重开（那是转圈 60 秒的根源）。
  Future<void> _resumeSeek(double position, int ticket) async {
    final target = Duration(milliseconds: (position * 1000).round());
    // 先把记忆位置夹到实际时长内，避免历史进度超过真实长度导致定位卡死。
    final duration = player.state.duration;
    if (duration > Duration.zero && target >= duration - const Duration(seconds: 2)) {
      return;
    }
    // 等 mpv 解析出时长 / 建立缓冲，最多等 6 秒。
    final waitUntil = DateTime.now().add(const Duration(seconds: 6));
    while (_current(ticket) && !_closed) {
      final state = player.state;
      if (state.duration > Duration.zero || state.buffer > Duration.zero) break;
      if (DateTime.now().isAfter(waitUntil)) {
        DiaryService.add('[Play] 续播等待缓冲超时，从头播放');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (!_current(ticket) || _closed) return;
    try {
      await player.seek(target).timeout(const Duration(seconds: 5));
    } on TimeoutException {
      DiaryService.add('[Play] 续播 seek 超时，从头播放');
      return;
    } catch (_) {
      return;
    }
    if (!_current(ticket) || _closed) return;
    _seekSequence++;
    _resumePosition = position;
    _syncDanmaku();
  }

  Future<void> _swap(int index, bool playWhenReady) async {
    final plan = _standbyPlan!;
    final next = _standby!;
    final previous = _player;
    final previousPlan = _plan;
    final volume = previous.state.volume;
    unawaited(saveProgress());
    _preloader.clear();
    final ticket = ++_generation;
    _seekSequence++;
    _pendingError = false;
    _errorTimer?.cancel();
    _health.reset();
    _recovery.reset();
    _playIntent = playWhenReady;
    _resumePosition = 0;
    _openedAt = 0;
    _index = index;
    _error = null;
    _localFailure = false;
    _loginRequired = false;
    _loading = false;
    _standbyPlan = null;
    _standbyIndex = -1;
    _standbyOpen = false;
    _player = next;
    _standby = previous;
    _plan = plan;
    _bind();
    _openedIndex = index;
    _acceptErrors = true;
    final stopping = previous.stop().catchError((Object _) {});
    if (previousPlan != null) unawaited(_release(previousPlan.session));
    danmaku.setPlan(plan);
    _notify();
    _syncDanmaku();
    try {
      await _limitCache(next, false);
      await next.setVolume(volume);
      await _setRate(_rate);
      await stopping;
      await _selectAudio(next, true);
      if (_current(ticket) && _foreground && _playIntent) await next.play();
    } catch (_) {
      if (_current(ticket)) _queueRecovery('open_exception');
    }
  }

  void _prime() {
    final standby = _standby;
    final next = _index + 1;
    if (_closed ||
        standby == null ||
        _standbyIndex >= 0 ||
        !_preloader.ready ||
        next >= detail.episodes.length) {
      return;
    }
    _standbyIndex = next;
    final plan = _preloader.take(
      detail.drama,
      detail.episodes[next],
      quality: _quality,
      online: _online,
    );
    if (plan == null) {
      _standbyIndex = -1;
      return;
    }
    _standbyPlan = plan;
    unawaited(_open(standby, plan));
  }

  Future<void> _open(Player standby, PlaybackPlan plan) async {
    try {
      await _configure(standby, plan);
      await _limitCache(standby, true);
      await _selectAudio(standby, false);
      await standby.open(
        Media(plan.url, httpHeaders: plan.headers),
        play: false,
      );
    } catch (_) {
      if (identical(_standbyPlan, plan)) _dropStandby();
      return;
    }
    if (_closed || !identical(_standbyPlan, plan)) return;
    _standbyOpen = true;
    _standbyAt = DateTime.now();
    _notify();
  }

  void _dropStandby() {
    final plan = _standbyPlan;
    final opened = _standbyOpen || plan != null;
    _standbyPlan = null;
    _standbyIndex = -1;
    _standbyOpen = false;
    if (opened) unawaited(_standby?.stop().catchError((Object _) {}));
    if (plan != null) unawaited(_release(plan.session));
  }

  Future<void> _limitCache(Player target, bool limited) async {
    final platform = target.platform;
    if (platform is! NativePlayer) return;
    await platform.setProperty(
      'demuxer-max-bytes',
      '${(limited ? 4 : 32) * 1024 * 1024}',
    );
  }

  Future<int?> networkSpeed() async {
    final platform = player.platform;
    if (_closed || local || platform is! NativePlayer) return null;
    try {
      final value = await platform.getProperty('cache-speed');
      return double.tryParse(value)?.round();
    } catch (_) {
      return null;
    }
  }

  Future<void> _selectAudio(Player target, bool enabled) async {
    final platform = target.platform;
    if (platform is! NativePlayer || !Platform.isIOS) return;
    await platform.setProperty('aid', enabled ? 'auto' : 'no');
  }

  void start(int index, {double position = 0}) {
    if (!_usable) return;
    // 关闭「记忆播放」时忽略上层传入的续播位置，与构造函数保持一致。
    if (!store.playbackPreferences.rememberProgress) position = 0;
    final wasEngaged = _engaged;
    _engaged = true;
    if (index != _index ||
        (position - _openedAt).abs() > .5 ||
        _error != null) {
      unawaited(play(index, position: position));
      return;
    }
    _playIntent = true;
    if (!wasEngaged) unawaited(_limitCache(player, false));
    if (ready) unawaited(player.play());
  }

  Future<void> retry() =>
      play(_index, position: currentPosition, playWhenReady: true);

  Future<void> switchOnline() {
    _online = true;
    return retry();
  }

  Future<bool> next() async {
    if (!hasNext) return false;
    await play(_index + 1);
    return true;
  }

  Future<bool> previous() async {
    if (!hasPrevious) return false;
    await play(_index - 1);
    return true;
  }

  void togglePlayback() {
    if (!_usable || !ready) return;
    // 用「意图」而不是 player.state.playing 判断方向：playing 是原生回流状态，
    // 连续点击（双击/快速连点）时它还没更新，会两次读到同一个值导致互相抵消。
    // _playIntent 在这里即时翻转，是点击的唯一权威状态。
    final resuming = !_playIntent;
    _playIntent = resuming;
    DiaryService.add('[Diag] 点播放/暂停 -> ${resuming ? '播放' : '暂停'} pos=${player.state.position.inMilliseconds} playing=${player.state.playing}');
    endBoost();
    _health.reset();
    if (resuming && player.state.completed) {
      unawaited(play(_index));
      return;
    }
    // 回前台点播放：入队补设 hwdec（不 await，见 _queueHwdecOnResume），让
    // 这次 video-reconfig 走硬解 copy，同时不拖慢点击响应。
    if (resuming && Platform.isIOS) _queueHwdecOnResume();
    if (resuming && _staleAudio) {
      _staleAudio = false;
      unawaited(player.seek(player.state.position).then((_) {
        if (_playIntent) unawaited(player.play());
      }));
    } else {
      // 用显式 play/pause 而非 playOrPause：后者同样读滞后的 playing 状态，
      // 快速连点时可能连续两次都判成同一个动作。
      unawaited((resuming ? player.play() : player.pause()).catchError((Object _) {}));
    }
    if (!resuming) unawaited(saveProgress());
    _syncDanmaku();
  }

  Future<bool> seekTo(Duration target) async {
    if (!_usable || !ready) return false;
    // 手动拖到片尾触发点之后时，本次不再自动跳过片尾，避免正在回看片尾被切走。
    final duration = player.state.duration;
    if (duration > Duration.zero && _skipRange.outroSeconds > 0) {
      final trigger = outroTriggerSeconds(
        introSeconds: _skipRange.introSeconds,
        outroSeconds: _skipRange.outroSeconds,
        durationSeconds: duration.inSeconds,
      );
      if (trigger != null && target.inSeconds >= trigger) {
        _outroArmed = false;
      }
    }
    final ticket = ++_seekSequence;
    final generation = _generation;
    danmaku.beginSeek();
    var succeeded = false;
    try {
      await player.seek(target);
      succeeded = true;
    } catch (_) {
    } finally {
      if (!_closed && ticket == _seekSequence && generation == _generation) {
        danmaku.endSeek(succeeded ? target : player.state.position);
      }
    }
    return succeeded;
  }

  Duration? seekBy(int seconds) {
    final duration = player.state.duration;
    if (!ready || duration <= Duration.zero) return null;
    final target = Duration(
      milliseconds: (player.state.position.inMilliseconds + seconds * 1000)
          .clamp(0, duration.inMilliseconds),
    );
    unawaited(seekTo(target));
    return target;
  }

  Future<void> _setRate(double value) {
    _rates = _rates
        .catchError((Object _) {})
        .then((_) => player.setRate(value));
    return _rates.catchError((Object _) {});
  }

  void beginBoost() {
    if (!ready || _boostTimer != null || _boosting) return;
    _boostTimer = Timer(const Duration(milliseconds: 350), () {
      _boostTimer = null;
      if (_closed ||
          !ready ||
          !player.state.playing ||
          player.state.completed) {
        return;
      }
      _boosting = true;
      unawaited(_setRate(_rate));
      _notify();
    });
  }

  void holdBoost() {
    if (!_usable || _boosting) return;
    _boostTimer?.cancel();
    _boostTimer = null;
    _boosting = true;
    unawaited(_setRate(_rate));
    _notify();
  }

  void setBoostLocked(bool locked) {
    if (_boostLocked == locked) return;
    if (locked) {
      holdBoost();
      _boostLocked = true;
      _notify();
    } else {
      _boostLocked = false;
      endBoost();
      _notify();
    }
  }

  bool endBoost() {
    if (_boostLocked) return false;
    final boosted = _boosting;
    _boostTimer?.cancel();
    _boostTimer = null;
    _boosting = false;
    if (boosted) {
      unawaited(_setRate(_speed));
      _notify();
    }
    return boosted;
  }

  void setVolume(double value) {
    final volume = value.clamp(0.0, 100.0);
    if (volume > 0) {
      _unmutedVolume = volume;
      _volumeTimer?.cancel();
      _volumeTimer = Timer(const Duration(milliseconds: 500), _saveVolume);
    }
    _applyVolume(volume);
  }

  void _saveVolume() {
    _volumeTimer = null;
    unawaited(store.setPlayerVolume(_unmutedVolume).catchError((Object _) {}));
  }

  void _applyVolume(double volume) {
    if (!player.state.playing) _staleAudio = true;
    unawaited(player.setVolume(volume));
  }

  double changeVolume(double delta) {
    final volume = (player.state.volume + delta).clamp(0.0, 100.0);
    setVolume(volume);
    return volume;
  }

  double toggleMute() {
    final current = player.state.volume;
    if (current > 0) _unmutedVolume = current;
    final target = current > 0 ? 0.0 : _unmutedVolume;
    _applyVolume(target);
    return target;
  }

  Future<void> _savePreferences(PlaybackPreferences preferences) async {
    if (!_usable) throw StateError('当前用户已变更');
    await store.setPlaybackPreferences(preferences);
    if (!_usable) throw StateError('当前用户已变更');
  }

  /// 倍速写回默认播放偏好：换集、换季与下次打开都沿用当前倍速，
  /// 避免看短剧时每切一集都要重新调一次。
  Future<void> setSpeed(double value) async {
    if (value == _speed) return;
    final previous = _speed;
    _speed = value;
    _notify();
    if (!_boosting) await _setRate(value);
    try {
      await _savePreferences(_preferences);
    } catch (_) {
      // 写盘失败只回滚倍速，不影响当前播放，也不让 UI 层未等待的调用抛出。
      if (_speed == value) {
        _speed = previous;
        _notify();
        if (!_boosting) await _setRate(_speed);
      }
    }
  }

  Future<void> setVideoFit(VideoFit value) async {
    if (value == _videoFit) return;
    final previous = _videoFit;
    _videoFit = value;
    _notify();
    try {
      await _savePreferences(_preferences);
    } catch (_) {
      if (_videoFit == value) {
        _videoFit = previous;
        _notify();
      }
      rethrow;
    }
  }

  Future<void> setQuality(int value) async {
    if (value == _quality) return;
    await _savePreferences(_preferences.copyWith(quality: value));
    _quality = value;
    _preloader.clear();
    _notify();
    if (_plan?.local == true) return;
    await play(
      _index,
      position: currentPosition,
      playWhenReady: _error != null || player.state.playing,
    );
  }

  Future<void> setDanmakuMerge(bool merge) async {
    if (_preferences.danmakuMerge == merge) return;
    await _savePreferences(_preferences.copyWith(danmakuMerge: merge));
    danmaku.setMerge(merge);
  }

  Future<void> toggleDanmaku() async {
    if (!danmakuSupported) return;
    final enabled = !_danmakuEnabled;
    await _savePreferences(_preferences.copyWith(danmaku: enabled));
    _danmakuEnabled = enabled;
    danmaku.setEnabled(enabled);
    _syncDanmaku();
    _notify();
  }

  Future<void> setDanmakuScale(double value) async {
    final scale = value.clamp(danmakuScaleMin, danmakuScaleMax);
    await _savePreferences(_preferences.copyWith(danmakuScale: scale));
    _notify();
  }

  Future<void> setDanmakuColor(int value) async {
    await _savePreferences(_preferences.copyWith(danmakuColor: value));
    _notify();
  }

  Future<void> setDanmakuOpacity(double value) async {
    final opacity = value.clamp(.1, 1.0);
    await _savePreferences(_preferences.copyWith(danmakuOpacity: opacity));
    _notify();
  }

  Future<void> setDanmakuBold(bool value) async {
    await _savePreferences(_preferences.copyWith(danmakuBold: value));
    _notify();
  }

  Future<void> setDanmakuStroke(double value) async {
    final stroke = value.clamp(danmakuStrokeMin, danmakuStrokeMax);
    await _savePreferences(_preferences.copyWith(danmakuStroke: stroke));
    _notify();
  }

  Future<void> setDanmakuShadow(double value) async {
    final shadow = value.clamp(danmakuShadowMin, danmakuShadowMax);
    await _savePreferences(_preferences.copyWith(danmakuShadow: shadow));
    _notify();
  }

  Future<void> setDanmakuSpeed(double value) async {
    final speed = value.clamp(danmakuSpeedMin, danmakuSpeedMax);
    await _savePreferences(_preferences.copyWith(danmakuSpeed: speed));
    _notify();
  }

  Future<void> setDanmakuCoverage(DanmakuCoverage value) async {
    await _savePreferences(_preferences.copyWith(danmakuCoverage: value));
    _notify();
  }

  Future<void> setDanmakuWords(List<String> words) async {
    final normalized = normalizeDanmakuWords(words);
    await _savePreferences(_preferences.copyWith(danmakuWords: normalized));
    _notify();
  }

  void setForeground(bool visible) {
    if (_closed || _foreground == visible) return;
    DiaryService.add('[Diag] setForeground=$visible intent=$_playIntent pos=${player.state.position.inMilliseconds} playing=${player.state.playing}');
    DiaryService.add(visible ? '[Play] 应用回到前台' : '[Play] 应用不可见，暂停播放');
    _foreground = visible;
    _health.reset();
    _sync();
    if (!visible) {
      endBoost();
      _playIntent = false;
      unawaited(player.pause());
      unawaited(saveProgress());
    } else {
      if (_pendingError) _queueRecovery('foreground_pending_error');
    }
  }

  Future<void> saveProgress({bool quiet = false}) async {
    if (!_engaged || _openedIndex < 0 || store.profileEpoch != _epoch) return;
    final position = player.state.position.inMilliseconds / 1000;
    final duration = player.state.duration.inMilliseconds / 1000;
    if (position < .1) return;
    final key = '${detail.drama.id}:$_openedIndex:$position:$duration';
    if (_savedProgressKey == key &&
        _saveWarning == null &&
        (quiet || !_savedQuietly)) {
      return;
    }
    final entry = WatchEntry(
      drama: repository.catalogUpdates.current(detail.drama),
      episode: detail.episodes[_openedIndex].number,
      position: position,
      duration: duration,
      updatedAt: DateTime.now(),
    );
    try {
      await store.saveWatch(entry, quiet: quiet);
      _savedProgressKey = key;
      _savedQuietly = quiet;
      if (_saveWarning != null) {
        _saveWarning = null;
        _notify();
      }
    } catch (_) {
      if (_saveWarning == null) {
        _saveWarning = '观看进度尚未保存，请检查存储空间后重试。';
        _notify();
      }
    }
  }

  @override
  void dispose() {
    unawaited(saveProgress());
    _closed = true;
    _generation++;
    store.removeListener(_accessChanged);
    store.removeListener(_syncBlockedWords);
    _saveTimer?.cancel();
    _healthTimer?.cancel();
    _errorTimer?.cancel();
    _boostTimer?.cancel();
    _stallTimer?.cancel();
    _volumeTimer?.cancel();
    _sleepTimer?.cancel();
    if (_volumeTimer != null) _saveVolume();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    danmaku.dispose();
    _preloader.dispose();
    final session = _plan?.session ?? '';
    unawaited(_release(session));
    final standbyPlan = _standbyPlan;
    if (standbyPlan != null) unawaited(_release(standbyPlan.session));
    final standby = _standby;
    unawaited(_loader.close().catchError((Object _) {}));
    unawaited(
      _operations.catchError((Object _) {}).then((_) async {
        await _rates.catchError((Object _) {});
        await player.dispose();
        await standby?.dispose();
      }),
    );
    super.dispose();
  }
}
