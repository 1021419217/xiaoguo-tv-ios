import 'package:flutter/material.dart';

/// 设置菜单图标瓦片：直接复刻 Telegram iOS 的 `renderSettingsIcon`
/// （PresentationResourcesSettings.swift + Gradient + Backdrop + 圆角 8/30）。
///
/// 13 枚 90x90 成品图标由 Telegram 官方 30x30 矢量白符号
/// （TelegramUI/Images.xcassets/Item List/Icons/*.pdf）按原算法离线合成：
///   iOS 系统色纯色底 → Gradient(plusLighter) → Backdrop(overlay) → 白色符号 → 圆角 8/30 裁切
/// 放在 assets/settings_icons/ic_*.png，运行时直接铺满，不再需要混合模式或运行时绘制。
enum SettingsHubGlyph {
  palette,
  play,
  personCircle,
  sourceAccounts,
  internalDrive,
  history,
  download,
  downloadCircle,
  downloadTray,
  modules,
  diagnostics,
  sources,
  proxy,
  about,
  speed,
  folder;

  /// 兜底映射：调用处未显式传 glyph 时也不退化为细线描边图标。
  static SettingsHubGlyph of(IconData? icon) {
    if (icon == Icons.palette || icon == Icons.palette_outlined) return palette;
    if (icon == Icons.play_arrow_rounded || icon == Icons.play_arrow ||
        icon == Icons.play_arrow_outlined) return play;
    if (icon == Icons.manage_accounts || icon == Icons.manage_accounts_outlined ||
        icon == Icons.person_outline_rounded || icon == Icons.person_rounded ||
        icon == Icons.account_circle_outlined || icon == Icons.account_circle) return personCircle;
    if (icon == Icons.storage || icon == Icons.sd_storage ||
        icon == Icons.dns_rounded || icon == Icons.folder_outlined ||
        icon == Icons.folder_rounded) return internalDrive;
    if (icon == Icons.history_rounded || icon == Icons.history ||
        icon == Icons.history_toggle_off) return history;
    if (icon == Icons.download_rounded || icon == Icons.download ||
        icon == Icons.download_for_offline_rounded) return download;
    if (icon == Icons.extension_rounded || icon == Icons.extension ||
        icon == Icons.extension_off_rounded) return modules;
    if (icon == Icons.receipt_long_rounded || icon == Icons.receipt_long) return diagnostics;
    if (icon == Icons.link_rounded || icon == Icons.link) return sources;
    if (icon == Icons.language_rounded || icon == Icons.language) return proxy;
    if (icon == Icons.info_rounded || icon == Icons.info ||
        icon == Icons.info_outline) return about;
    if (icon == Icons.speed_rounded || icon == Icons.speed) return speed;
    if (icon == Icons.folder_open_rounded || icon == Icons.folder_open ||
        icon == Icons.folder) return folder;
    return palette;
  }
}

/// Telegram iOS 原色板（PresentationResourcesSettings.swift）。
/// 保留原有常量名与字段，兼容设置页、侧栏及子页面的既有引用。
class SettingsHubTint {
  const SettingsHubTint(this.base, this.asset);

  static const orange = SettingsHubTint(Color(0xFFFF9F0A), 'assets/settings_icons/bg_orange.png');
  static const blue = SettingsHubTint(Color(0xFF0A84FF), 'assets/settings_icons/bg_blue.png');
  static const green = SettingsHubTint(Color(0xFF34C759), 'assets/settings_icons/bg_green.png');
  static const red = SettingsHubTint(Color(0xFFFF453A), 'assets/settings_icons/bg_red.png');
  static const violet = SettingsHubTint(Color(0xFF5E5CE6), 'assets/settings_icons/bg_violet.png');
  static const purple = SettingsHubTint(Color(0xFFAF52DE), 'assets/settings_icons/bg_purple.png');
  static const lightBlue = SettingsHubTint(Color(0xFF32ADE6), 'assets/settings_icons/bg_lightBlue.png');
  static const teal = SettingsHubTint(Color(0xFF00C7BE), 'assets/settings_icons/bg_teal.png');
  static const gray = SettingsHubTint(Color(0xFF8E8E93), 'assets/settings_icons/bg_gray.png');
  static const pinkViolet = SettingsHubTint(Color(0xFFD073FF), 'assets/settings_icons/bg_pinkViolet.png');

  /// 兼容旧引用：暖橙即系统 orange。
  static const warm = orange;

  final Color base;
  final String asset;
}

/// glyph → Telegram 官方合成图标（含底色、高光与白符号）
extension on SettingsHubGlyph {
  String get asset => switch (this) {
        SettingsHubGlyph.palette => 'assets/settings_icons/ic_appearance.png',
        SettingsHubGlyph.play => 'assets/settings_icons/ic_play.png',
        SettingsHubGlyph.personCircle => 'assets/settings_icons/ic_profile.png',
        SettingsHubGlyph.sourceAccounts => 'assets/settings_icons/ic_members.png',
        SettingsHubGlyph.internalDrive => 'assets/settings_icons/ic_storage.png',
        SettingsHubGlyph.history => 'assets/settings_icons/ic_history.png',
        SettingsHubGlyph.download => 'assets/settings_icons/ic_download.png',
        SettingsHubGlyph.downloadCircle => 'assets/settings_icons/ic_download.png',
        SettingsHubGlyph.downloadTray => 'assets/settings_icons/ic_download.png',
        SettingsHubGlyph.modules => 'assets/settings_icons/ic_icons.png',
        SettingsHubGlyph.diagnostics => 'assets/settings_icons/ic_diagnostics.png',
        SettingsHubGlyph.sources => 'assets/settings_icons/ic_sources.png',
        SettingsHubGlyph.proxy => 'assets/settings_icons/ic_shieldprx.png',
        SettingsHubGlyph.about => 'assets/settings_icons/ic_about.png',
        SettingsHubGlyph.speed => 'assets/settings_icons/ic_speed.png',
        SettingsHubGlyph.folder => 'assets/settings_icons/ic_folder.png',
      };
}

class SettingsHubIcon extends StatelessWidget {
  const SettingsHubIcon({
    super.key,
    this.icon,
    this.glyph,
    required this.tint,
    this.size = 30,
    this.foreground = Colors.white,
  });

  final IconData? icon;
  final SettingsHubGlyph? glyph;
  final SettingsHubTint tint;
  final double size;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final effective = glyph ?? SettingsHubGlyph.of(icon);
    return Image.asset(
      effective.asset,
      width: size,
      height: size,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
  }
}
