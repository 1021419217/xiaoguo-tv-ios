import 'package:flutter/material.dart';

/// 设置菜单图标瓦片：thesvg.org 现成品牌图标 + 暗/亮双底座离线合成。
///
/// 13 枚设置入口各选一枚语义贴合的彩色品牌图标
/// （Multi-Scrobbler / ShareX / Thunderstore / Bitwarden / Uptime Kuma /
/// Figma / Infuse / Feedly / Google Drive / Redis / OpenVPN / Keycloak / Apple），
/// 统一裁透明边后按 65x65 居中放入 95x95 圆角矩形底座：
///   深色：深灰渐变 + 1px 内高光；白天：浅灰渐变 + 细描边与内高光；
///   白天模式的 Apple 换官方 mono 黑色版，避免纯白图标在浅底隐身。
/// 成品放在 assets/settings_icons/ic_*_dark.png 与 ic_*_light.png，
/// 运行时按 Theme.of(context).brightness 切换，不再需要混合模式或运行时绘制。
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

/// glyph → 成品图标资源名（不含明暗后缀与扩展名）
extension on SettingsHubGlyph {
  String get asset => switch (this) {
        SettingsHubGlyph.palette => 'assets/settings_icons/ic_appearance',
        SettingsHubGlyph.play => 'assets/settings_icons/ic_play',
        SettingsHubGlyph.personCircle => 'assets/settings_icons/ic_profile',
        SettingsHubGlyph.sourceAccounts => 'assets/settings_icons/ic_members',
        SettingsHubGlyph.internalDrive => 'assets/settings_icons/ic_storage',
        SettingsHubGlyph.history => 'assets/settings_icons/ic_history',
        SettingsHubGlyph.download => 'assets/settings_icons/ic_download',
        SettingsHubGlyph.downloadCircle => 'assets/settings_icons/ic_folder',
        SettingsHubGlyph.downloadTray => 'assets/settings_icons/ic_folder',
        SettingsHubGlyph.modules => 'assets/settings_icons/ic_icons',
        SettingsHubGlyph.diagnostics => 'assets/settings_icons/ic_diagnostics',
        SettingsHubGlyph.sources => 'assets/settings_icons/ic_sources',
        SettingsHubGlyph.proxy => 'assets/settings_icons/ic_shieldprx',
        SettingsHubGlyph.about => 'assets/settings_icons/ic_about',
        SettingsHubGlyph.speed => 'assets/settings_icons/ic_speed',
        SettingsHubGlyph.folder => 'assets/settings_icons/ic_folder',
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      '${effective.asset}_${isDark ? 'dark' : 'light'}.png',
      width: size,
      height: size,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
  }
}
