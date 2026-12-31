import 'package:flutter/foundation.dart';

import '../../models.dart';

/// 首页 Hero 当前海报：全屏氛围背景（DshBackdrop）跟随它模糊渲染。
/// 轮播翻页时由 HeroCarousel 写入，背景交叉淡入到新海报。
abstract final class HeroAmbience {
  static final ValueNotifier<Drama?> current = ValueNotifier<Drama?>(null);
}
