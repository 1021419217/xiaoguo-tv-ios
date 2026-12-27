import 'package:flutter/material.dart';

/// 对齐「有个果」SettingsHubRow 的 30x30 瓦片。底色质感照搬 Telegram iOS 开源的
/// `renderSettingsIcon`（PresentationResourcesSettings.swift + gradient.pdf + Backdrop）：
/// iOS 系统色纯色底 → Gradient(plusLighter) 顶部亮面 → Backdrop(overlay) 边缘高光，
/// 三步按原算法预合成成 assets/settings_icons/bg_*.png（90x90）；
/// 白色实心符号来自 Phosphor Icons Fill（MIT，256 圆润几何），每枚按真实图形 bbox
/// 去掉自带留白、最大边统一占色块 60%（与 Telegram 截图实测 54%~68% 同量级），
/// nonZero 保留内部镂空，圆角 8 裁切。
enum SettingsHubGlyph {
  palette,
  play,
  personCircle,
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

  /// 兜底映射：即使调用处未显式传 glyph，也绝不退化为细线描边图标。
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

/// Telegram iOS 设置菜单同款多彩色板：10 个 iOS 系统色（纯色底）。
/// 饱满的明暗层次不是渐变算出来的，而是 底色 → Gradient(plusLighter) →
/// Backdrop(overlay) 预合成的成品底图（与 renderSettingsIcon 同算法）。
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 8 / 30),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 底图 = 纯色底 + Gradient(plusLighter) + Backdrop(overlay) 的预合成成品
            // （90x90，与 Telegram renderSettingsIcon 同算法；Flutter 的 DecorationImage
            // 没有 blendMode，所以离线按原算法合成成一张 PNG 再直接铺满）。
            Image.asset(
              tint.asset,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
            ),
            CustomPaint(
              painter: _HubSymbolPainter(effective, foreground, size / 30),
            ),
          ],
        ),
      ),
    );
  }
}

final Map<SettingsHubGlyph, Path Function()> _glyphBuilders = {
  // Phosphor Fill: palette (MIT)
  SettingsHubGlyph.palette: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(200.77, 53.89);
    p.cubicTo(181.41, 34.72, 155.25, 23.97, 128, 24);
    p.lineTo(126.93, 24);
    p.cubicTo(69.91, 24.59, 24, 70.98, 24, 128);
    p.cubicTo(24, 171, 50.58, 207.06, 93.36, 222.17);
    p.cubicTo(103.15, 225.62, 114.01, 224.11, 122.48, 218.11);
    p.cubicTo(130.96, 212.12, 136, 202.38, 136, 192);
    p.cubicTo(136, 183.16, 143.16, 176, 152, 176);
    p.lineTo(198.21, 176);
    p.cubicTo(213.17, 176.07, 226.15, 165.72, 229.41, 151.12);
    p.cubicTo(231.2, 143.25, 232.07, 135.19, 232, 127.12);
    p.cubicTo(231.79, 99.52, 220.55, 73.15, 200.77, 53.89);
    p.close();
    p.moveTo(84, 168);
    p.cubicTo(77.37, 168, 72, 162.63, 72, 156);
    p.cubicTo(72, 149.37, 77.37, 144, 84, 144);
    p.cubicTo(90.63, 144, 96, 149.37, 96, 156);
    p.cubicTo(96, 162.63, 90.63, 168, 84, 168);
    p.close();
    p.moveTo(84, 112);
    p.cubicTo(77.37, 112, 72, 106.63, 72, 100);
    p.cubicTo(72, 93.37, 77.37, 88, 84, 88);
    p.cubicTo(90.63, 88, 96, 93.37, 96, 100);
    p.cubicTo(96, 106.63, 90.63, 112, 84, 112);
    p.close();
    p.moveTo(128, 88);
    p.cubicTo(121.37, 88, 116, 82.63, 116, 76);
    p.cubicTo(116, 69.37, 121.37, 64, 128, 64);
    p.cubicTo(134.63, 64, 140, 69.37, 140, 76);
    p.cubicTo(140, 82.63, 134.63, 88, 128, 88);
    p.close();
    p.moveTo(172, 112);
    p.cubicTo(165.37, 112, 160, 106.63, 160, 100);
    p.cubicTo(160, 93.37, 165.37, 88, 172, 88);
    p.cubicTo(178.63, 88, 184, 93.37, 184, 100);
    p.cubicTo(184, 106.63, 178.63, 112, 172, 112);
    p.close();
    return p;
  },
  // Phosphor Fill: play-circle (MIT)
  SettingsHubGlyph.play: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(128, 24);
    p.cubicTo(70.56, 24, 24, 70.56, 24, 128);
    p.cubicTo(24, 185.44, 70.56, 232, 128, 232);
    p.cubicTo(185.44, 232, 232, 185.44, 232, 128);
    p.cubicTo(231.94, 70.59, 185.41, 24.06, 128, 24);
    p.close();
    p.moveTo(168.55, 134.58);
    p.lineTo(116.55, 170.58);
    p.cubicTo(114.1, 172.27, 110.92, 172.47, 108.29, 171.09);
    p.cubicTo(105.65, 169.7, 104, 166.97, 104, 164);
    p.lineTo(104, 92);
    p.cubicTo(104, 89.03, 105.65, 86.3, 108.29, 84.91);
    p.cubicTo(110.92, 83.53, 114.1, 83.73, 116.55, 85.42);
    p.lineTo(168.55, 121.42);
    p.cubicTo(170.71, 122.91, 172, 125.37, 172, 128);
    p.cubicTo(172, 130.63, 170.71, 133.09, 168.55, 134.58);
    p.close();
    return p;
  },
  // Phosphor Fill: user-circle (MIT)
  SettingsHubGlyph.personCircle: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(172, 120);
    p.cubicTo(172, 144.3, 152.3, 164, 128, 164);
    p.cubicTo(103.7, 164, 84, 144.3, 84, 120);
    p.cubicTo(84, 95.7, 103.7, 76, 128, 76);
    p.cubicTo(152.29, 76.03, 171.97, 95.71, 172, 120);
    p.close();
    p.moveTo(232, 128);
    p.cubicTo(232, 185.44, 185.44, 232, 128, 232);
    p.cubicTo(70.56, 232, 24, 185.44, 24, 128);
    p.cubicTo(24, 70.56, 70.56, 24, 128, 24);
    p.cubicTo(185.41, 24.06, 231.94, 70.59, 232, 128);
    p.close();
    p.moveTo(216, 128);
    p.cubicTo(215.97, 104.07, 206.21, 81.18, 188.96, 64.59);
    p.cubicTo(171.7, 48, 148.45, 39.15, 124.53, 40.07);
    p.cubicTo(77.43, 41.89, 39.87, 81.12, 40, 128.25);
    p.cubicTo(40.05, 149.71, 47.96, 170.4, 62.24, 186.41);
    p.cubicTo(68.06, 177.97, 75.44, 170.74, 84, 165.1);
    p.cubicTo(85.5, 164.11, 87.47, 164.24, 88.83, 165.42);
    p.cubicTo(111.3, 184.86, 144.64, 184.86, 167.11, 165.42);
    p.cubicTo(168.47, 164.24, 170.44, 164.11, 171.94, 165.1);
    p.cubicTo(180.51, 170.74, 187.9, 177.97, 193.73, 186.41);
    p.cubicTo(208.08, 170.34, 216.01, 149.55, 216, 128);
    p.close();
    return p;
  },
  // Phosphor Fill: database (MIT)
  SettingsHubGlyph.internalDrive: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(128, 24);
    p.cubicTo(74.17, 24, 32, 48.6, 32, 80);
    p.lineTo(32, 176);
    p.cubicTo(32, 207.4, 74.17, 232, 128, 232);
    p.cubicTo(181.83, 232, 224, 207.4, 224, 176);
    p.lineTo(224, 80);
    p.cubicTo(224, 48.6, 181.83, 24, 128, 24);
    p.close();
    p.moveTo(208, 128);
    p.cubicTo(208, 137.62, 200.12, 147.43, 186.39, 154.92);
    p.cubicTo(170.93, 163.35, 150.19, 168, 128, 168);
    p.cubicTo(105.81, 168, 85.07, 163.35, 69.61, 154.92);
    p.cubicTo(55.88, 147.43, 48, 137.62, 48, 128);
    p.lineTo(48, 111.36);
    p.cubicTo(65.06, 126.36, 94.23, 136, 128, 136);
    p.cubicTo(161.77, 136, 190.94, 126.32, 208, 111.36);
    p.close();
    p.moveTo(186.39, 202.92);
    p.cubicTo(170.93, 211.35, 150.19, 216, 128, 216);
    p.cubicTo(105.81, 216, 85.07, 211.35, 69.61, 202.92);
    p.cubicTo(55.88, 195.43, 48, 185.62, 48, 176);
    p.lineTo(48, 159.36);
    p.cubicTo(65.06, 174.36, 94.23, 184, 128, 184);
    p.cubicTo(161.77, 184, 190.94, 174.32, 208, 159.36);
    p.lineTo(208, 176);
    p.cubicTo(208, 185.62, 200.12, 195.43, 186.39, 202.92);
    p.close();
    return p;
  },
  // Phosphor Fill: clock-counter-clockwise (MIT)
  SettingsHubGlyph.history: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(224, 128);
    p.cubicTo(224, 166.32, 201.21, 200.98, 166.02, 216.15);
    p.cubicTo(130.83, 231.33, 89.98, 224.12, 62.11, 197.82);
    p.cubicTo(58.9, 194.78, 58.75, 189.71, 61.79, 186.5);
    p.cubicTo(64.83, 183.29, 69.9, 183.14, 73.11, 186.18);
    p.cubicTo(105.03, 216.29, 155.25, 215.07, 185.67, 183.45);
    p.cubicTo(216.09, 151.82, 215.35, 101.59, 184.02, 70.87);
    p.cubicTo(152.69, 40.14, 102.45, 40.4, 71.43, 71.43);
    p.cubicTo(67.9, 75, 64.58, 78.51, 61.35, 82);
    p.lineTo(77.66, 98.34);
    p.cubicTo(79.95, 100.63, 80.64, 104.07, 79.4, 107.06);
    p.cubicTo(78.16, 110.05, 75.24, 112, 72, 112);
    p.lineTo(32, 112);
    p.cubicTo(27.58, 112, 24, 108.42, 24, 104);
    p.lineTo(24, 64);
    p.cubicTo(24, 60.76, 25.95, 57.84, 28.94, 56.6);
    p.cubicTo(31.93, 55.36, 35.37, 56.05, 37.66, 58.34);
    p.lineTo(50, 70.7);
    p.cubicTo(53.22, 67.21, 56.54, 63.7, 60.06, 60.15);
    p.cubicTo(87.51, 32.66, 128.82, 24.42, 164.71, 39.27);
    p.cubicTo(200.61, 54.13, 224.01, 89.15, 224, 128);
    p.close();
    p.moveTo(128, 72);
    p.cubicTo(123.58, 72, 120, 75.58, 120, 80);
    p.lineTo(120, 128);
    p.cubicTo(120, 130.81, 121.47, 133.41, 123.88, 134.86);
    p.lineTo(163.88, 158.86);
    p.cubicTo(166.33, 160.33, 169.38, 160.38, 171.88, 159);
    p.cubicTo(174.38, 157.61, 175.95, 155, 176, 152.14);
    p.cubicTo(176.05, 149.28, 174.57, 146.61, 172.12, 145.14);
    p.lineTo(136, 123.47);
    p.lineTo(136, 80);
    p.cubicTo(136, 75.58, 132.42, 72, 128, 72);
    p.close();
    return p;
  },
  // Phosphor Fill: download-simple (MIT)
  SettingsHubGlyph.download: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(224, 144);
    p.lineTo(224, 208);
    p.cubicTo(224, 212.42, 220.42, 216, 216, 216);
    p.lineTo(40, 216);
    p.cubicTo(35.58, 216, 32, 212.42, 32, 208);
    p.lineTo(32, 144);
    p.cubicTo(32, 139.58, 35.58, 136, 40, 136);
    p.cubicTo(44.42, 136, 48, 139.58, 48, 144);
    p.lineTo(48, 200);
    p.lineTo(208, 200);
    p.lineTo(208, 144);
    p.cubicTo(208, 139.58, 211.58, 136, 216, 136);
    p.cubicTo(220.42, 136, 224, 139.58, 224, 144);
    p.close();
    p.moveTo(122.34, 149.66);
    p.cubicTo(123.84, 151.16, 125.88, 152.01, 128, 152.01);
    p.cubicTo(130.12, 152.01, 132.16, 151.16, 133.66, 149.66);
    p.lineTo(173.66, 109.66);
    p.cubicTo(175.95, 107.37, 176.64, 103.93, 175.4, 100.94);
    p.cubicTo(174.16, 97.95, 171.24, 96, 168, 96);
    p.lineTo(136, 96);
    p.lineTo(136, 32);
    p.cubicTo(136, 27.58, 132.42, 24, 128, 24);
    p.cubicTo(123.58, 24, 120, 27.58, 120, 32);
    p.lineTo(120, 96);
    p.lineTo(88, 96);
    p.cubicTo(84.76, 96, 81.84, 97.95, 80.6, 100.94);
    p.cubicTo(79.36, 103.93, 80.05, 107.37, 82.34, 109.66);
    p.close();
    return p;
  },
  // Phosphor Fill: arrow-circle-down (MIT)
  SettingsHubGlyph.downloadCircle: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(128, 24);
    p.cubicTo(70.56, 24, 24, 70.56, 24, 128);
    p.cubicTo(24, 185.44, 70.56, 232, 128, 232);
    p.cubicTo(185.44, 232, 232, 185.44, 232, 128);
    p.cubicTo(231.94, 70.59, 185.41, 24.06, 128, 24);
    p.close();
    p.moveTo(165.66, 141.66);
    p.lineTo(133.66, 173.66);
    p.cubicTo(132.16, 175.16, 130.12, 176.01, 128, 176.01);
    p.cubicTo(125.88, 176.01, 123.84, 175.16, 122.34, 173.66);
    p.lineTo(90.34, 141.66);
    p.cubicTo(87.21, 138.53, 87.21, 133.47, 90.34, 130.34);
    p.cubicTo(93.47, 127.21, 98.53, 127.21, 101.66, 130.34);
    p.lineTo(120, 148.69);
    p.lineTo(120, 88);
    p.cubicTo(120, 83.58, 123.58, 80, 128, 80);
    p.cubicTo(132.42, 80, 136, 83.58, 136, 88);
    p.lineTo(136, 148.69);
    p.lineTo(154.34, 130.34);
    p.cubicTo(157.47, 127.21, 162.53, 127.21, 165.66, 130.34);
    p.cubicTo(168.79, 133.47, 168.79, 138.53, 165.66, 141.66);
    p.close();
    return p;
  },
  // Phosphor Fill: download (MIT)
  SettingsHubGlyph.downloadTray: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(74.34, 85.66);
    p.cubicTo(71.21, 82.53, 71.21, 77.47, 74.34, 74.34);
    p.cubicTo(77.47, 71.21, 82.53, 71.21, 85.66, 74.34);
    p.lineTo(120, 108.69);
    p.lineTo(120, 24);
    p.cubicTo(120, 19.58, 123.58, 16, 128, 16);
    p.cubicTo(132.42, 16, 136, 19.58, 136, 24);
    p.lineTo(136, 108.69);
    p.lineTo(170.34, 74.34);
    p.cubicTo(173.47, 71.21, 178.53, 71.21, 181.66, 74.34);
    p.cubicTo(184.79, 77.47, 184.79, 82.53, 181.66, 85.66);
    p.lineTo(133.66, 133.66);
    p.cubicTo(132.16, 135.16, 130.12, 136.01, 128, 136.01);
    p.cubicTo(125.88, 136.01, 123.84, 135.16, 122.34, 133.66);
    p.close();
    p.moveTo(240, 136);
    p.lineTo(240, 200);
    p.cubicTo(240, 208.84, 232.84, 216, 224, 216);
    p.lineTo(32, 216);
    p.cubicTo(23.16, 216, 16, 208.84, 16, 200);
    p.lineTo(16, 136);
    p.cubicTo(16, 127.16, 23.16, 120, 32, 120);
    p.lineTo(84.4, 120);
    p.cubicTo(85.46, 120, 86.48, 120.42, 87.23, 121.17);
    p.lineTo(111, 145);
    p.cubicTo(115.5, 149.52, 121.62, 152.06, 128, 152.06);
    p.cubicTo(134.38, 152.06, 140.5, 149.52, 145, 145);
    p.lineTo(168.8, 121.2);
    p.cubicTo(169.54, 120.45, 170.54, 120.02, 171.6, 120);
    p.lineTo(224, 120);
    p.cubicTo(232.84, 120, 240, 127.16, 240, 136);
    p.close();
    p.moveTo(200, 168);
    p.cubicTo(200, 161.37, 194.63, 156, 188, 156);
    p.cubicTo(181.37, 156, 176, 161.37, 176, 168);
    p.cubicTo(176, 174.63, 181.37, 180, 188, 180);
    p.cubicTo(194.63, 180, 200, 174.63, 200, 168);
    p.close();
    return p;
  },
  // Phosphor Fill: puzzle-piece (MIT)
  SettingsHubGlyph.modules: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(165.78, 224);
    p.lineTo(208, 224);
    p.cubicTo(216.84, 224, 224, 216.84, 224, 208);
    p.lineTo(224, 170.35);
    p.cubicTo(223.99, 167.69, 222.65, 165.2, 220.43, 163.73);
    p.cubicTo(218.21, 162.25, 215.4, 161.98, 212.94, 163);
    p.cubicTo(210.11, 164.17, 207.07, 164.77, 204, 164.77);
    p.cubicTo(190.77, 164.77, 180, 153.67, 180, 140.04);
    p.cubicTo(180, 126.41, 190.77, 115.31, 204, 115.31);
    p.cubicTo(207.07, 115.31, 210.11, 115.91, 212.94, 117.08);
    p.cubicTo(215.41, 118.1, 218.24, 117.82, 220.46, 116.33);
    p.cubicTo(222.68, 114.84, 224.01, 112.33, 224, 109.65);
    p.lineTo(224, 72);
    p.cubicTo(224, 63.16, 216.84, 56, 208, 56);
    p.lineTo(171.78, 56);
    p.cubicTo(171.93, 54.67, 172, 53.34, 172, 52);
    p.cubicTo(172, 32.12, 155.88, 16, 136, 16);
    p.cubicTo(116.12, 16, 100, 32.12, 100, 52);
    p.cubicTo(100, 53.34, 100.07, 54.67, 100.22, 56);
    p.lineTo(64, 56);
    p.cubicTo(55.16, 56, 48, 63.16, 48, 72);
    p.lineTo(48, 104.22);
    p.cubicTo(46.67, 104.07, 45.34, 104, 44, 104);
    p.cubicTo(24.12, 104, 8, 120.12, 8, 140);
    p.cubicTo(8, 159.88, 24.12, 176, 44, 176);
    p.cubicTo(45.34, 176, 46.67, 175.93, 48, 175.78);
    p.lineTo(48, 208);
    p.cubicTo(48, 216.84, 55.16, 224, 64, 224);
    p.lineTo(106.22, 224);
    return p;
  },
  // Phosphor Fill: wrench (MIT)
  SettingsHubGlyph.diagnostics: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(232, 96);
    p.cubicTo(232.02, 120.33, 219.76, 143.02, 199.4, 156.33);
    p.cubicTo(179.04, 169.65, 153.34, 171.78, 131.06, 162);
    p.lineTo(79, 222.22);
    p.cubicTo(78.88, 222.36, 78.74, 222.51, 78.61, 222.64);
    p.cubicTo(66.11, 235.14, 45.85, 235.14, 33.35, 222.64);
    p.cubicTo(20.85, 210.14, 20.85, 189.88, 33.35, 177.38);
    p.cubicTo(33.49, 177.25, 33.63, 177.11, 33.78, 176.99);
    p.lineTo(94, 124.94);
    p.cubicTo(82.99, 99.76, 87.26, 70.51, 105.01, 49.53);
    p.cubicTo(122.75, 28.55, 150.88, 19.49, 177.54, 26.16);
    p.cubicTo(180.28, 26.85, 182.46, 28.93, 183.26, 31.64);
    p.cubicTo(184.07, 34.34, 183.39, 37.28, 181.47, 39.35);
    p.lineTo(144, 80);
    p.lineTo(149.66, 106.35);
    p.lineTo(176, 112);
    p.lineTo(216.65, 74.48);
    p.cubicTo(218.72, 72.56, 221.66, 71.88, 224.36, 72.69);
    p.cubicTo(227.07, 73.49, 229.15, 75.67, 229.84, 78.41);
    p.cubicTo(231.28, 84.16, 232, 90.07, 232, 96);
    p.close();
    return p;
  },
  // Phosphor Fill: link (MIT)
  SettingsHubGlyph.sources: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(208, 32);
    p.lineTo(48, 32);
    p.cubicTo(39.16, 32, 32, 39.16, 32, 48);
    p.lineTo(32, 208);
    p.cubicTo(32, 216.84, 39.16, 224, 48, 224);
    p.lineTo(208, 224);
    p.cubicTo(216.84, 224, 224, 216.84, 224, 208);
    p.lineTo(224, 48);
    p.cubicTo(224, 39.16, 216.84, 32, 208, 32);
    p.close();
    p.moveTo(115.7, 192.49);
    p.cubicTo(97.23, 205.08, 72.2, 201.54, 57.95, 184.32);
    p.cubicTo(43.69, 167.1, 44.88, 141.86, 60.7, 126.06);
    p.lineTo(86.07, 100.69);
    p.cubicTo(102.99, 83.8, 130.4, 83.8, 147.32, 100.69);
    p.cubicTo(151.71, 105.06, 155.11, 110.32, 157.27, 116.12);
    p.cubicTo(158.27, 118.8, 157.77, 121.81, 155.94, 124.02);
    p.cubicTo(154.12, 126.22, 151.27, 127.29, 148.44, 126.82);
    p.cubicTo(145.62, 126.34, 143.27, 124.4, 142.27, 121.72);
    p.cubicTo(139, 113.03, 131.55, 106.59, 122.47, 104.62);
    p.cubicTo(113.39, 102.66, 103.94, 105.44, 97.37, 112);
    p.lineTo(72, 137.37);
    p.cubicTo(62.03, 147.34, 61.29, 163.25, 70.27, 174.1);
    p.cubicTo(79.26, 184.96, 95.03, 187.2, 106.68, 179.28);
    p.cubicTo(109.04, 177.52, 112.17, 177.19, 114.84, 178.43);
    p.cubicTo(117.51, 179.67, 119.28, 182.27, 119.46, 185.21);
    p.cubicTo(119.63, 188.15, 118.18, 190.94, 115.68, 192.49);
    p.close();
    p.moveTo(195.31, 129.94);
    p.lineTo(169.94, 155.31);
    p.cubicTo(161.84, 163.46, 150.81, 168.03, 139.32, 168);
    p.lineTo(139.32, 168);
    p.cubicTo(121.27, 167.98, 105.13, 156.78, 98.79, 139.88);
    p.cubicTo(97.79, 137.2, 98.29, 134.19, 100.12, 131.98);
    p.cubicTo(101.94, 129.78, 104.79, 128.71, 107.62, 129.18);
    p.cubicTo(110.44, 129.66, 112.79, 131.6, 113.79, 134.28);
    p.cubicTo(117.79, 144.9, 127.93, 151.95, 139.28, 152);
    p.lineTo(139.28, 152);
    p.cubicTo(146.53, 152.02, 153.49, 149.14, 158.6, 144);
    p.lineTo(184, 118.63);
    p.cubicTo(193.97, 108.66, 194.71, 92.75, 185.73, 81.9);
    p.cubicTo(176.74, 71.04, 160.97, 68.8, 149.32, 76.72);
    p.cubicTo(146.96, 78.48, 143.83, 78.81, 141.16, 77.57);
    p.cubicTo(138.49, 76.33, 136.72, 73.73, 136.54, 70.79);
    p.cubicTo(136.37, 67.85, 137.82, 65.06, 140.32, 63.51);
    p.cubicTo(158.79, 50.98, 183.76, 54.55, 198, 71.74);
    p.cubicTo(212.23, 88.93, 211.07, 114.13, 195.32, 129.94);
    p.close();
    return p;
  },
  // Phosphor Fill: globe-simple (MIT)
  SettingsHubGlyph.proxy: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(128, 24);
    p.lineTo(128, 24);
    p.cubicTo(70.56, 24, 24, 70.56, 24, 128);
    p.cubicTo(24, 185.44, 70.56, 232, 128, 232);
    p.cubicTo(185.44, 232, 232, 185.44, 232, 128);
    p.cubicTo(231.93, 70.59, 185.41, 24.07, 128, 24);
    p.close();
    p.moveTo(215.62, 120);
    p.lineTo(175.79, 120);
    p.cubicTo(174, 83.49, 159.94, 57.67, 148.41, 42.4);
    p.cubicTo(185.12, 51.21, 212.14, 82.41, 215.63, 120);
    p.close();
    p.moveTo(96.23, 136);
    p.lineTo(159.77, 136);
    p.cubicTo(157.46, 177.61, 137.54, 203.11, 128, 213);
    p.cubicTo(118.45, 203.1, 98.54, 177.6, 96.23, 136);
    p.close();
    p.moveTo(96.23, 120);
    p.cubicTo(98.54, 78.39, 118.46, 52.89, 128, 43);
    p.cubicTo(137.55, 52.93, 157.46, 78.43, 159.77, 120);
    p.close();
    p.moveTo(148.41, 213.6);
    p.cubicTo(159.94, 198.33, 173.97, 172.51, 175.79, 136);
    p.lineTo(215.63, 136);
    p.cubicTo(212.14, 173.59, 185.12, 204.79, 148.41, 213.6);
    p.close();
    return p;
  },
  // Phosphor Fill: info (MIT)
  SettingsHubGlyph.about: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(128, 24);
    p.cubicTo(70.56, 24, 24, 70.56, 24, 128);
    p.cubicTo(24, 185.44, 70.56, 232, 128, 232);
    p.cubicTo(185.44, 232, 232, 185.44, 232, 128);
    p.cubicTo(231.94, 70.59, 185.41, 24.06, 128, 24);
    p.close();
    p.moveTo(124, 72);
    p.cubicTo(130.63, 72, 136, 77.37, 136, 84);
    p.cubicTo(136, 90.63, 130.63, 96, 124, 96);
    p.cubicTo(117.37, 96, 112, 90.63, 112, 84);
    p.cubicTo(112, 77.37, 117.37, 72, 124, 72);
    p.close();
    p.moveTo(136, 184);
    p.cubicTo(127.16, 184, 120, 176.84, 120, 168);
    p.lineTo(120, 128);
    p.cubicTo(115.58, 128, 112, 124.42, 112, 120);
    p.cubicTo(112, 115.58, 115.58, 112, 120, 112);
    p.cubicTo(128.84, 112, 136, 119.16, 136, 128);
    p.lineTo(136, 168);
    p.cubicTo(140.42, 168, 144, 171.58, 144, 176);
    p.cubicTo(144, 180.42, 140.42, 184, 136, 184);
    p.close();
    return p;
  },
  // Phosphor Fill: gauge (MIT)
  SettingsHubGlyph.speed: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(240, 152);
    p.lineTo(240, 176);
    p.cubicTo(240, 184.84, 232.84, 192, 224, 192);
    p.lineTo(115.93, 192);
    p.cubicTo(114.43, 192, 113.05, 191.16, 112.36, 189.82);
    p.cubicTo(111.68, 188.48, 111.81, 186.87, 112.69, 185.65);
    p.lineTo(174.27, 101);
    p.cubicTo(176.92, 97.48, 176.32, 92.49, 172.9, 89.7);
    p.cubicTo(171.19, 88.37, 169.02, 87.8, 166.87, 88.1);
    p.cubicTo(164.73, 88.4, 162.8, 89.56, 161.53, 91.31);
    p.lineTo(89.53, 190.37);
    p.cubicTo(88.76, 191.41, 87.54, 192.02, 86.25, 192);
    p.lineTo(32, 192);
    p.cubicTo(23.16, 192, 16, 184.84, 16, 176);
    p.lineTo(16, 153.13);
    p.cubicTo(16, 151.34, 16, 149.56, 16.13, 147.8);
    p.cubicTo(16.24, 145.67, 18, 144, 20.13, 144);
    p.lineTo(48, 144);
    p.cubicTo(50.22, 144, 52.34, 143.09, 53.85, 141.47);
    p.cubicTo(55.37, 139.86, 56.15, 137.68, 56, 135.47);
    p.cubicTo(55.63, 131.19, 52.02, 127.93, 47.73, 128);
    p.lineTo(23.92, 128);
    p.cubicTo(22.68, 128, 21.52, 127.43, 20.76, 126.45);
    p.cubicTo(20, 125.47, 19.74, 124.2, 20.05, 123);
    p.cubicTo(32.05, 79.16, 69.71, 45.87, 115.57, 40.72);
    p.cubicTo(116.7, 40.6, 117.83, 40.96, 118.68, 41.73);
    p.cubicTo(119.53, 42.49, 120.01, 43.58, 120, 44.72);
    p.lineTo(120, 72);
    p.cubicTo(120, 74.22, 120.91, 76.34, 122.53, 77.85);
    p.cubicTo(124.14, 79.37, 126.32, 80.15, 128.53, 80);
    p.cubicTo(132.81, 79.63, 136.07, 76.02, 136, 71.73);
    p.lineTo(136, 44.67);
    p.cubicTo(135.99, 43.53, 136.47, 42.44, 137.32, 41.68);
    p.cubicTo(138.17, 40.91, 139.3, 40.55, 140.43, 40.67);
    p.cubicTo(186.25, 45.82, 224.25, 78.48, 236.23, 123);
    p.cubicTo(236.54, 124.2, 236.28, 125.47, 235.52, 126.45);
    p.cubicTo(234.76, 127.43, 233.59, 128, 232.35, 128);
    p.lineTo(208.27, 128);
    p.cubicTo(203.99, 127.94, 200.39, 131.2, 200.02, 135.47);
    p.cubicTo(199.87, 137.68, 200.65, 139.86, 202.17, 141.47);
    p.cubicTo(203.68, 143.09, 205.8, 144, 208.02, 144);
    p.lineTo(235.94, 144);
    p.cubicTo(238.1, 144, 239.86, 145.71, 239.94, 147.86);
    p.cubicTo(240, 149.23, 240, 150.61, 240, 152);
    p.close();
    return p;
  },
  // Phosphor Fill: folder (MIT)
  SettingsHubGlyph.folder: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(216, 72);
    p.lineTo(131.31, 72);
    p.lineTo(104, 44.69);
    p.cubicTo(101.01, 41.68, 96.94, 39.99, 92.69, 40);
    p.lineTo(40, 40);
    p.cubicTo(31.16, 40, 24, 47.16, 24, 56);
    p.lineTo(24, 200.62);
    p.cubicTo(24.02, 209.11, 30.9, 215.99, 39.39, 216);
    p.lineTo(216.89, 216);
    p.cubicTo(225.23, 215.99, 231.99, 209.23, 232, 200.89);
    p.lineTo(232, 88);
    p.cubicTo(232, 79.16, 224.84, 72, 216, 72);
    p.close();
    p.moveTo(40, 56);
    p.lineTo(92.69, 56);
    p.lineTo(108.69, 72);
    p.lineTo(40, 72);
    p.close();
    return p;
  },
};

/// 每枚 Phosphor 图形在 256 坐标系里的真实 bbox（浏览器 getBBox 实测），
/// 用于去掉图形自带留白、把最大边统一折算到色块 60%（18/30）。
final Map<SettingsHubGlyph, Rect> _glyphBounds = {
  SettingsHubGlyph.palette: const Rect.fromLTRB(24, 24, 232, 223.99),
  SettingsHubGlyph.play: const Rect.fromLTRB(24, 24, 232, 232),
  SettingsHubGlyph.personCircle: const Rect.fromLTRB(24, 24, 232, 232),
  SettingsHubGlyph.internalDrive: const Rect.fromLTRB(32, 24, 224, 232),
  SettingsHubGlyph.history: const Rect.fromLTRB(24, 31.97, 224, 224),
  SettingsHubGlyph.download: const Rect.fromLTRB(32, 24, 224, 216),
  SettingsHubGlyph.downloadCircle: const Rect.fromLTRB(24, 24, 232, 232),
  SettingsHubGlyph.downloadTray: const Rect.fromLTRB(16, 16, 240, 216),
  SettingsHubGlyph.modules: const Rect.fromLTRB(8, 16.02, 224, 224),
  SettingsHubGlyph.diagnostics: const Rect.fromLTRB(23.99, 24, 232, 232),
  SettingsHubGlyph.sources: const Rect.fromLTRB(32, 32, 224, 224),
  SettingsHubGlyph.proxy: const Rect.fromLTRB(24, 24, 232, 232),
  SettingsHubGlyph.about: const Rect.fromLTRB(24, 24, 232, 232),
  SettingsHubGlyph.speed: const Rect.fromLTRB(16, 40.65, 240, 192),
  SettingsHubGlyph.folder: const Rect.fromLTRB(24, 40, 232, 216),
};

/// 用 Phosphor Fill 官方矢量轮廓（256 坐标系）绘制白色实心符号（Telegram 同款
/// 纯白蒙版）：先按真实 bbox 去留白，再把最大边统一缩放到色块 60%（18/30）并居中，
/// 与 Telegram 截图实测占比（54%~68%）同量级；nonZero 保留内部镂空。
class _HubSymbolPainter extends CustomPainter {
  const _HubSymbolPainter(this.glyph, this.color, this.scale);

  static const double _maxSide = 18; // 30 * 60%

  final SettingsHubGlyph glyph;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _glyphBuilders[glyph]?.call();
    final b = _glyphBounds[glyph];
    if (path == null || b == null) return;
    final k = _maxSide / (b.width > b.height ? b.width : b.height);
    final w = b.width * k;
    final h = b.height * k;
    canvas.save();
    canvas.scale(scale);
    canvas.translate((30 - w) / 2, (30 - h) / 2);
    canvas.scale(k);
    canvas.translate(-b.left, -b.top);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HubSymbolPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.scale != scale;
}
