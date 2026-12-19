import 'dart:math' as math;
import 'dart:ui' show Size;

import 'catalog_sort.dart';

// 1.1x 档位多余（和 1.0x / 1.25x 太接近），已移除。
const playbackSpeeds = [.5, .75, 1.0, 1.25, 1.5, 2.0, 3.0];
const boostSpeeds = [1.5, 2.0, 2.5, 3.0, 4.0];

/// 播放设置面板的连续倍速滑杆（上游做法）：0.5x～3.0x，步进 0.05x。
const minPlaybackSpeed = 0.5;
const maxPlaybackSpeed = 3.0;
const playbackStepsPerUnit = 20;

double snapPlaybackSpeed(double speed) =>
    ((speed * playbackStepsPerUnit).round() / playbackStepsPerUnit)
        .clamp(minPlaybackSpeed, maxPlaybackSpeed)
        .toDouble();

List<double> playbackSpeedOptions(double current) {
  if (playbackSpeeds.contains(current)) return playbackSpeeds;
  return ([...playbackSpeeds, current]..sort());
}

/// 横向滑动一整屏快进/快退的跨度（毫秒），档位从慢到快。
const swipeSeekSpans = [
  120000,
  180000,
  240000,
  360000,
  480000,
  600000,
  720000,
];
const defaultSwipeSeekSpan = 240000;

String swipeSeekSpanLabel(int ms) => '${ms ~/ 1000} 秒/屏';
const danmakuColors = [
  0xFFFFFFFF,
  0xFFFFE066,
  0xFF66E0FF,
  0xFFFF8FB8,
  0xFF8CF08C,
];

enum TelevisionDecoder { optimized, hardware, software }

enum DanmakuCoverage {
  quarter(.25, '顶部四分之一'),
  half(.5, '顶部一半'),
  full(1, '全部');

  const DanmakuCoverage(this.fraction, this.label);

  final double fraction;
  final String label;
}

enum VideoFit {
  auto('自动'),
  stretch('拉伸'),
  crop('裁切'),
  fitWidth('等宽'),
  fitHeight('等高'),
  original('原始'),
  ratio4x3('4:3'),
  ratio16x9('16:9');

  const VideoFit(this.label);

  final String label;

  Size size(Size box, Size video, double pixelRatio) {
    final aspect = video.width / video.height;
    double long(double ratio) => aspect < 1 ? 1 / ratio : ratio;
    Size fit(double aspect, double Function(double, double) pick) {
      final height = pick(box.height, box.width / aspect);
      return Size(height * aspect, height);
    }

    return switch (this) {
      auto => fit(aspect, math.min),
      stretch => box,
      crop => fit(aspect, math.max),
      fitWidth => Size(box.width, box.width / aspect),
      fitHeight => Size(box.height * aspect, box.height),
      original => video / pixelRatio,
      ratio4x3 => fit(long(4 / 3), math.min),
      ratio16x9 => fit(long(16 / 9), math.min),
    };
  }
}

const danmakuScaleMin = .6;
const danmakuScaleMax = 2.0;

const danmakuStrokeMin = 0.0;
const danmakuStrokeMax = 6.0;

const danmakuShadowMin = 0.0;
const danmakuShadowMax = 12.0;

const danmakuSpeedMin = .5;
const danmakuSpeedMax = 2.0;

const danmakuWordLength = 40;
const danmakuWordLimit = 60;

class PlaybackPreferences {
  const PlaybackPreferences({
    this.speed = 1,
    this.boostSpeed = 2,
    this.quality = 0,
    this.autoAdvance = true,
    this.rememberProgress = true,
    this.danmaku = true,
    this.danmakuScale = 1,
    this.danmakuColor = 0xFFFFFFFF,
    this.danmakuOpacity = 1,
    this.danmakuBold = true,
    this.danmakuStroke = 0,
    this.danmakuShadow = 3,
    this.danmakuCoverage = DanmakuCoverage.half,
    this.danmakuSpeed = 1,
    this.danmakuMerge = false,
    this.danmakuWords = const [],
    this.preload = true,
    this.televisionDecoder = TelevisionDecoder.optimized,
    this.preopen,
    this.doubleTapSeek = true,
    this.swipeSeekSpan = defaultSwipeSeekSpan,
    this.swipeSeekHaptic = true,
    this.swipeLevels = true,
    this.swipeEpisodes = false,
    this.progressLine = true,
    this.showClock = true,
    this.showNetworkSpeed = true,
    this.autoHideControls = true,
    // 电脑端：不隐藏播控（播控栏恒显，不再 0.5 秒后自动收起）。
    this.keepControls = false,
    this.hideSystemBars = true,
    this.portraitStyleForWide = false,
    this.autoLandscapeForWide = false,
    this.autoPictureInPicture = false,
    this.videoFit = VideoFit.auto,
  });

  final double speed;
  final int quality;
  final bool autoAdvance;

  /// 记忆播放：点开视频是否从上次进度续播。关闭后一律从头播，
  /// 绕开 mpv 在 HLS 中间分片定位的长时间缓冲（部分站源会因此转圈）。
  final bool rememberProgress;
  final bool danmaku;
  final double danmakuScale;
  final int danmakuColor;
  final double danmakuOpacity;
  final bool danmakuBold;
  final double danmakuStroke;
  final double danmakuShadow;
  final DanmakuCoverage danmakuCoverage;
  final double danmakuSpeed;
  final bool danmakuMerge;
  final double boostSpeed;

  String get boostLabel =>
      '${boostSpeed % 1 == 0 ? boostSpeed.toInt() : boostSpeed} 倍速';
  final List<String> danmakuWords;
  final bool preload;
  final TelevisionDecoder televisionDecoder;
  final bool? preopen;
  final bool doubleTapSeek;
  final int swipeSeekSpan;
  final bool swipeSeekHaptic;
  final bool swipeLevels;
  final bool swipeEpisodes;
  final bool progressLine;
  final bool showClock;
  final bool showNetworkSpeed;
  final bool autoHideControls;

  /// 电脑端不隐藏播控：开启后播放时播控栏一直显示，不自动隐藏。
  final bool keepControls;
  final bool hideSystemBars;
  final bool portraitStyleForWide;

  /// 横屏视频一进入播放就自动切到锁定横屏。与 [portraitStyleForWide] 互斥。
  final bool autoLandscapeForWide;
  final bool autoPictureInPicture;
  final VideoFit videoFit;

  bool preopens({required bool television}) => preopen ?? !television;

  PlaybackPreferences copyWith({
    double? speed,
    int? quality,
    bool? autoAdvance,
    bool? rememberProgress,
    bool? danmaku,
    double? danmakuScale,
    int? danmakuColor,
    double? danmakuOpacity,
    bool? danmakuBold,
    double? danmakuStroke,
    double? danmakuShadow,
    DanmakuCoverage? danmakuCoverage,
    double? danmakuSpeed,
    bool? danmakuMerge,
    double? boostSpeed,
    List<String>? danmakuWords,
    bool? preload,
    TelevisionDecoder? televisionDecoder,
    bool? preopen,
    bool? doubleTapSeek,
    int? swipeSeekSpan,
    bool? swipeSeekHaptic,
    bool? swipeLevels,
    bool? swipeEpisodes,
    bool? progressLine,
    bool? showClock,
    bool? showNetworkSpeed,
    bool? autoHideControls,
    bool? keepControls,
    bool? hideSystemBars,
    bool? portraitStyleForWide,
    bool? autoLandscapeForWide,
    bool? autoPictureInPicture,
    VideoFit? videoFit,
  }) => PlaybackPreferences(
    speed: speed ?? this.speed,
    quality: quality ?? this.quality,
    autoAdvance: autoAdvance ?? this.autoAdvance,
    rememberProgress: rememberProgress ?? this.rememberProgress,
    danmaku: danmaku ?? this.danmaku,
    danmakuScale: danmakuScale ?? this.danmakuScale,
    danmakuColor: danmakuColor ?? this.danmakuColor,
    danmakuOpacity: danmakuOpacity ?? this.danmakuOpacity,
    danmakuBold: danmakuBold ?? this.danmakuBold,
    danmakuStroke: danmakuStroke ?? this.danmakuStroke,
    danmakuShadow: danmakuShadow ?? this.danmakuShadow,
    danmakuCoverage: danmakuCoverage ?? this.danmakuCoverage,
    danmakuSpeed: danmakuSpeed ?? this.danmakuSpeed,
    danmakuMerge: danmakuMerge ?? this.danmakuMerge,
    boostSpeed: boostSpeed ?? this.boostSpeed,
    danmakuWords: danmakuWords ?? this.danmakuWords,
    preload: preload ?? this.preload,
    televisionDecoder: televisionDecoder ?? this.televisionDecoder,
    preopen: preopen ?? this.preopen,
    doubleTapSeek: doubleTapSeek ?? this.doubleTapSeek,
    swipeSeekSpan: swipeSeekSpan ?? this.swipeSeekSpan,
    swipeSeekHaptic: swipeSeekHaptic ?? this.swipeSeekHaptic,
    swipeLevels: swipeLevels ?? this.swipeLevels,
    swipeEpisodes: swipeEpisodes ?? this.swipeEpisodes,
    progressLine: progressLine ?? this.progressLine,
    showClock: showClock ?? this.showClock,
    showNetworkSpeed: showNetworkSpeed ?? this.showNetworkSpeed,
    autoHideControls: autoHideControls ?? this.autoHideControls,
    keepControls: keepControls ?? this.keepControls,
    hideSystemBars: hideSystemBars ?? this.hideSystemBars,
    portraitStyleForWide: portraitStyleForWide ?? this.portraitStyleForWide,
    autoLandscapeForWide: autoLandscapeForWide ?? this.autoLandscapeForWide,
    autoPictureInPicture: autoPictureInPicture ?? this.autoPictureInPicture,
    videoFit: videoFit ?? this.videoFit,
  );

  Map<String, dynamic> toJson() => {
    'speed': speed,
    'quality': quality,
    'autoAdvance': autoAdvance,
    'rememberProgress': rememberProgress,
    'danmaku': danmaku,
    'danmakuScale': danmakuScale,
    'danmakuColor': danmakuColor,
    'danmakuOpacity': danmakuOpacity,
    'danmakuBold': danmakuBold,
    'danmakuStroke': danmakuStroke,
    'danmakuShadow': danmakuShadow,
    'danmakuCoverage': danmakuCoverage.name,
    'danmakuSpeed': danmakuSpeed,
    'danmakuMerge': danmakuMerge,
    'boostSpeed': boostSpeed,
    'danmakuWords': danmakuWords,
    'preload': preload,
    'televisionDecoder': televisionDecoder.name,
    if (preopen != null) 'preopen': preopen,
    'doubleTapSeek': doubleTapSeek,
    'swipeSeekSpan': swipeSeekSpan,
    'swipeSeekHaptic': swipeSeekHaptic,
    'swipeLevels': swipeLevels,
    'swipeEpisodes': swipeEpisodes,
    'progressLine': progressLine,
    'showClock': showClock,
    'showNetworkSpeed': showNetworkSpeed,
    'autoHideControls': autoHideControls,
    'keepControls': keepControls,
    'hideSystemBars': hideSystemBars,
    'portraitStyleForWide': portraitStyleForWide,
    'autoLandscapeForWide': autoLandscapeForWide,
    'autoPictureInPicture': autoPictureInPicture,
    'videoFit': videoFit.name,
  };

  factory PlaybackPreferences.fromJson(Map<String, dynamic> value) {
    final speed = (value['speed'] as num? ?? 1).toDouble();
    final quality = value['quality'] as int? ?? 0;
    final boostSpeed = (value['boostSpeed'] as num? ?? 2).toDouble();
    final autoAdvance = value['autoAdvance'] as bool? ?? true;
    final rememberProgress = value['rememberProgress'] as bool? ?? true;
    final danmaku = value['danmaku'] as bool? ?? true;
    final preload = value['preload'] as bool? ?? true;
    final danmakuScale = (value['danmakuScale'] as num? ?? 1).toDouble();
    final danmakuColor = value['danmakuColor'] as int? ?? 0xFFFFFFFF;
    if (speed < minPlaybackSpeed ||
        speed > maxPlaybackSpeed ||
        quality < 0 ||
        quality > 4320) {
      throw const FormatException('播放偏好无效');
    }
    return PlaybackPreferences(
      speed: speed,
      boostSpeed: boostSpeeds.contains(boostSpeed) ? boostSpeed : 2,
      quality: quality,
      autoAdvance: autoAdvance,
      rememberProgress: rememberProgress,
      danmaku: danmaku,
      danmakuScale: danmakuScale.clamp(danmakuScaleMin, danmakuScaleMax),
      danmakuColor: danmakuColors.contains(danmakuColor)
          ? danmakuColor
          : 0xFFFFFFFF,
      danmakuOpacity: (value['danmakuOpacity'] as num? ?? 1).toDouble().clamp(
        0.1,
        1.0,
      ),
      danmakuBold: value['danmakuBold'] as bool? ?? true,
      danmakuStroke: (value['danmakuStroke'] as num? ?? 0).toDouble().clamp(
        danmakuStrokeMin,
        danmakuStrokeMax,
      ),
      danmakuShadow: (value['danmakuShadow'] as num? ?? 3).toDouble().clamp(
        danmakuShadowMin,
        danmakuShadowMax,
      ),
      danmakuCoverage:
          DanmakuCoverage.values.asNameMap()[value['danmakuCoverage']] ??
          DanmakuCoverage.half,
      danmakuSpeed: (value['danmakuSpeed'] as num? ?? 1).toDouble().clamp(
        danmakuSpeedMin,
        danmakuSpeedMax,
      ),
      danmakuMerge: value['danmakuMerge'] as bool? ?? false,
      danmakuWords: normalizeDanmakuWords(value['danmakuWords']),
      preload: preload,
      televisionDecoder:
          TelevisionDecoder.values.asNameMap()[value['televisionDecoder']] ??
          TelevisionDecoder.optimized,
      preopen: value['preopen'] as bool?,
      doubleTapSeek: value['doubleTapSeek'] as bool? ?? true,
      swipeSeekSpan: swipeSeekSpans.contains(value['swipeSeekSpan'])
          ? value['swipeSeekSpan'] as int
          : defaultSwipeSeekSpan,
      swipeSeekHaptic: value['swipeSeekHaptic'] as bool? ?? true,
      swipeLevels: value['swipeLevels'] as bool? ?? true,
      swipeEpisodes: value['swipeEpisodes'] as bool? ?? false,
      progressLine: value['progressLine'] as bool? ?? true,
      showClock: value['showClock'] as bool? ?? true,
      showNetworkSpeed: value['showNetworkSpeed'] as bool? ?? true,
      autoHideControls: value['autoHideControls'] as bool? ?? true,
      keepControls: value['keepControls'] as bool? ?? false,
      hideSystemBars: value['hideSystemBars'] as bool? ?? true,
      portraitStyleForWide: value['portraitStyleForWide'] as bool? ?? false,
      autoLandscapeForWide: value['autoLandscapeForWide'] as bool? ?? false,
      autoPictureInPicture: value['autoPictureInPicture'] as bool? ?? false,
      videoFit: VideoFit.values.asNameMap()[value['videoFit']] ?? VideoFit.auto,
    );
  }
}

List<String> normalizeDanmakuWords(Object? value) {
  if (value is! List) return const [];
  final words = <String>[];
  final keys = <String>{};
  for (final entry in value) {
    if (entry is! String) continue;
    final word = entry.trim();
    if (word.length > danmakuWordLength) continue;
    final key = normalizedSearchText(word);
    if (key.isEmpty || !keys.add(key)) continue;
    words.add(word);
    if (words.length >= danmakuWordLimit) break;
  }
  return List.unmodifiable(words);
}
