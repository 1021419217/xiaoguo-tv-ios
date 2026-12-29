import 'package:flutter/material.dart';

/// 重点色预设种子色：前 6 个沿用上游 Xanerix/guoapp 的 ThemeColor
/// （保持 name 与 seed 不变，兼容历史备份与已选设置），其余为扩充色。
enum ThemeColor {
  orange('暖橙', 0xFFFF664F),
  rose('玫红', 0xFFC25485),
  amber('琥珀', 0xFFB37000),
  teal('青绿', 0xFF009C84),
  blue('海蓝', 0xFF0089D0),
  violet('蓝紫', 0xFF7970D5),
  red('绯红', 0xFFE5484D),
  pink('樱粉', 0xFFF2559A),
  indigo('靛蓝', 0xFF5B5BD6),
  cyan('天青', 0xFF00A8C6),
  mint('薄荷', 0xFF30D158),
  lime('青柠', 0xFF8FC31F),
  brown('焦糖', 0xFFA97A4E),
  graphite('石墨', 0xFF8E8E93);

  const ThemeColor(this.label, this.seed);
  final String label;
  final int seed;

  static ThemeColor? byName(Object? name) =>
      values.where((color) => color.name == name).firstOrNull;
}

/// 与旧版「预设色板」一致：由种子色经 Material 3 派生出实际强调色，
/// 色阶比直接用种子色更柔和高级；选择器预览与 App 生效色统一走这里。
Color accentPresetColor(
  ThemeColor item, [
  Brightness brightness = Brightness.dark,
]) =>
    ColorScheme.fromSeed(seedColor: Color(item.seed), brightness: brightness)
        .primary;
