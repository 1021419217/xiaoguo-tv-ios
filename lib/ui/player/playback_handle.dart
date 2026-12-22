import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../core_bridge.dart';
import '../../local_store.dart';
import '../../models.dart';
import '../../playback_session.dart';

Player _player() {
  final player = Player(
    configuration: const PlayerConfiguration(
      bufferSize: 32 * 1024 * 1024,
      // 诊断用：error 级会把 libmpv 的具体原因吞掉，日志里只剩 Failed to open。
      // 提到 warn 后 playback_session 会把原生报错抄进「播放调试日记」。
      logLevel: MPVLogLevel.warn,
    ),
  );
  // 禁用 mpv 自带的 watch-later 自动续播：记忆播放由 session 自己按集
  // 定位；若 mpv 打开文件时再按自己的记录跳到上次位置，切集（主播放器
  // 或预热器）都可能凭空跳十几二十秒。创建时就下发，open 前生效。
  final platform = player.platform;
  if (platform is NativePlayer) {
    unawaited(
      platform
          .setProperty('resume-playback', 'no', waitForInitialization: true)
          .catchError((Object _) {}),
    );
    unawaited(
      platform
          .setProperty(
            'save-position-on-quit',
            'no',
            waitForInitialization: true,
          )
          .catchError((Object _) {}),
    );
  }
  return player;
}

class PlaybackHandle {
  PlaybackHandle({
    required AppRepository repository,
    required LocalStore store,
    required DramaDetail detail,
    required int index,
    double position = 0,
    bool autoplay = true,
    bool preopen = true,
  }) {
    final main = _player();
    final standby = preopen ? _player() : null;
    _videos[main] = VideoController(main);
    if (standby != null) _videos[standby] = VideoController(standby);
    session = PlaybackSession(
      repository: repository,
      store: store,
      detail: detail,
      player: main,
      standby: standby,
      index: index,
      position: position,
      autoplay: autoplay,
    );
  }

  late final PlaybackSession session;
  final _videos = <Player, VideoController>{};

  VideoController video(Player player) => _videos[player]!;

  void dispose() => session.dispose();
}
