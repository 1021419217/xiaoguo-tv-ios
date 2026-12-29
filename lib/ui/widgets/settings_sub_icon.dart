import 'package:flutter/material.dart';

/// 二级导航 / 值选择入口前置图标。
/// 取自 Phosphor Icons（MIT，https://github.com/phosphor-icons/core）官方 duotone SVG，
/// 离线渲染为深浅两套 PNG（assets/settings_sub_icons/ic_<key>_dark|light.png）。
/// 只给「点进去选或跳」的条目配图标；开关、单选选项、动作按钮一律留白。
const Map<String, String> _subIconMap = {
  // 二级导航 / 值选择入口：只有「点进去选或跳」的条目才配图标。
  // 纯开关（SwitchTile）、单选选项（ChoicePanel）、动作按钮一律无图标。
  '主题模式': 'appearance',
  '重点色': 'palette',
  '界面模式': 'desktop',
  '开屏自动模糊封面': 'eyeOff',
  '默认倍速': 'play',
  '长按倍速': 'speed',
  '默认清晰度': 'sliders',
  '默认画面比例': 'desktop',
  '默认画质': 'image',
  '同时下载数量': 'download',
  '当前下载目录': 'folder',
  '代理地址': 'proxy',
  '播放调试日记': 'diary',
  '历史': 'history',
  '下载管理': 'download',
  '模块': 'modules',
  '站源账号': 'account',
};

Widget? settingsSubIcon(BuildContext context, String title, {double size = 22}) {
  final key = _subIconMap[title];
  if (key == null) return null;
  final suffix = Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
  return Image.asset(
    'assets/settings_sub_icons/ic_${key}_$suffix.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
  );
}
