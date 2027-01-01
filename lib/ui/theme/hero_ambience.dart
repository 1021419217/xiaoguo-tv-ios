import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core_bridge.dart';
import '../../models.dart';

/// 首页 Hero 当前海报：全屏氛围背景（DshBackdrop）跟随它模糊渲染，
/// 同时把压暗降饱和后的柔和色调同步给全局主题与底栏，让二级页也跟随。
/// 轮播翻页时由 HeroCarousel 写入，背景交叉淡入到新海报。
abstract final class HeroAmbience {
  static final ValueNotifier<Drama?> current = ValueNotifier<Drama?>(null);

  /// 当前海报的柔和色调（L≈0.17、低饱和），供二级页底色、顶栏、底栏轻微跟随。
  /// null 表示用默认暮紫灰底色；关闭「海报氛围背景」时同样不写入。
  static final ValueNotifier<Color?> tint = ValueNotifier<Color?>(null);

  static const Color defaultDark = Color(0xFF1D1B1F);
  static String? _tintId;

  static bool hasTintFor(String id) => _tintId == id && tint.value != null;

  static void clearTint() {
    _tintId = null;
    if (tint.value != null) tint.value = null;
  }

  static void clear() {
    clearTint();
    if (current.value != null) current.value = null;
  }

  /// 从已缓存封面取 24×24 采样平均色，压到与默认底色同亮度级、降饱和，
  /// 只作为色温参考（混合比例由使用方控制），不做「取色太狠」的强染色。
  static Future<void> updateTint(AppRepository repository, Drama drama) async {
    String path;
    try {
      path = await repository.cover(drama);
    } catch (_) {
      return;
    }
    Color? soft;
    ui.Codec? codec;
    try {
      final bytes = await File(path).readAsBytes();
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
        allowUpscaling: false,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (data != null) {
        final buf = data.buffer.asUint8List();
        var r = 0;
        var g = 0;
        var b = 0;
        var n = 0;
        for (var i = 0; i + 3 < buf.length; i += 4) {
          if (buf[i + 3] < 128) continue;
          r += buf[i];
          g += buf[i + 1];
          b += buf[i + 2];
          n++;
        }
        if (n > 0) {
          final avg = Color.fromRGBO(r ~/ n, g ~/ n, b ~/ n, 1);
          final hsl = HSLColor.fromColor(avg);
          soft = hsl
              .withSaturation((hsl.saturation * 0.45).clamp(0.0, 0.42))
              .withLightness(0.17)
              .toColor();
        }
      }
    } catch (_) {
    } finally {
      codec?.dispose();
    }
    // 只有当前仍是这张海报时才写入，避免轮播快速切换时旧取色覆盖新海报。
    if (current.value?.id == drama.id) {
      _tintId = drama.id;
      // 近似色不通知：tint 变化会触发整个 MaterialApp 主题重建，
      // 分类横滑时相邻海报色差很小，跳过多余重建以消除闪烁与卡顿。
      final old = tint.value;
      final similar = old != null &&
          soft != null &&
          (old.r - soft.r).abs() < 8 &&
          (old.g - soft.g).abs() < 8 &&
          (old.b - soft.b).abs() < 8;
      if (!similar) tint.value = soft;
    }
  }
}
