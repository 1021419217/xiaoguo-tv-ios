import 'package:flutter/material.dart';

/// 对齐「有个果」SettingsHubRow：30x30、圆角 8 continuous、tint.gradient 垂直渐变、
/// 白色实心符号。全部符号采用 Apple 官方 SF Symbols 7 导出的真实矢量轮廓
/// （brendanballon/sfsymbols-svg），PathFillType.nonZero 还原内部镂空，
/// 不使用 Material 细线图标，保证所有设置入口视觉重量一致。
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

/// 垂直渐变色对，对应 SwiftUI 系统色 tint.gradient（上亮下深）。
class SettingsHubTint {
  const SettingsHubTint(this.top, this.bottom);

  /// 有个果深色暖主题的 accent (#FF9B7A 一档)。
  static const warm = SettingsHubTint(Color(0xFFFFA687), Color(0xFFF99878));
  static const blue = SettingsHubTint(Color(0xFF2E9EFF), Color(0xFF0A84FE));
  static const indigo = SettingsHubTint(Color(0xFF7C7AF9), Color(0xFF5E5CE6));
  static const green = SettingsHubTint(Color(0xFF54E077), Color(0xFF30D158));
  static const orange = warm;

  final Color top;
  final Color bottom;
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
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 8 / 30),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint.top, tint.bottom],
        ),
      ),
      child: CustomPaint(
        painter: _HubSymbolPainter(effective, foreground, size / 30),
      ),
    );
  }
}

const Map<SettingsHubGlyph, Path Function()> _glyphBuilders = {
  SettingsHubGlyph.palette: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.66, 7.78);
    p.quadraticBezierTo(13.57, 7.78, 11.85, 8.29);
    p.quadraticBezierTo(10.13, 8.80, 8.89, 9.74);
    p.quadraticBezierTo(7.65, 10.68, 6.97, 11.98);
    p.quadraticBezierTo(6.30, 13.28, 6.30, 14.87);
    p.quadraticBezierTo(6.30, 16.53, 7.01, 17.88);
    p.quadraticBezierTo(7.72, 19.23, 9.03, 20.20);
    p.quadraticBezierTo(10.34, 21.17, 12.16, 21.70);
    p.quadraticBezierTo(13.98, 22.22, 16.20, 22.22);
    p.quadraticBezierTo(17.88, 22.22, 19.26, 21.88);
    p.quadraticBezierTo(20.64, 21.53, 21.64, 20.90);
    p.quadraticBezierTo(22.63, 20.26, 23.17, 19.37);
    p.quadraticBezierTo(23.70, 18.48, 23.70, 17.39);
    p.quadraticBezierTo(23.70, 16.75, 23.47, 16.26);
    p.quadraticBezierTo(23.24, 15.78, 22.86, 15.42);
    p.quadraticBezierTo(22.48, 15.07, 22.03, 14.79);
    p.quadraticBezierTo(21.58, 14.52, 21.12, 14.30);
    p.quadraticBezierTo(20.67, 14.09, 20.30, 13.89);
    p.quadraticBezierTo(19.92, 13.69, 19.69, 13.47);
    p.quadraticBezierTo(19.45, 13.25, 19.45, 12.98);
    p.quadraticBezierTo(19.45, 12.71, 19.58, 12.50);
    p.quadraticBezierTo(19.70, 12.29, 19.89, 12.08);
    p.quadraticBezierTo(20.07, 11.88, 20.26, 11.65);
    p.quadraticBezierTo(20.44, 11.42, 20.57, 11.11);
    p.quadraticBezierTo(20.69, 10.81, 20.69, 10.38);
    p.quadraticBezierTo(20.69, 9.61, 20.06, 9.02);
    p.quadraticBezierTo(19.43, 8.44, 18.30, 8.11);
    p.quadraticBezierTo(17.16, 7.78, 15.66, 7.78);
    p.moveTo(15.48, 10.50);
    p.quadraticBezierTo(16.02, 10.50, 16.46, 10.76);
    p.quadraticBezierTo(16.90, 11.02, 17.16, 11.46);
    p.quadraticBezierTo(17.42, 11.90, 17.42, 12.43);
    p.quadraticBezierTo(17.42, 12.97, 17.16, 13.40);
    p.quadraticBezierTo(16.90, 13.84, 16.46, 14.10);
    p.quadraticBezierTo(16.02, 14.36, 15.48, 14.36);
    p.quadraticBezierTo(14.95, 14.36, 14.52, 14.10);
    p.quadraticBezierTo(14.08, 13.84, 13.82, 13.40);
    p.quadraticBezierTo(13.56, 12.97, 13.56, 12.43);
    p.quadraticBezierTo(13.56, 11.90, 13.82, 11.46);
    p.quadraticBezierTo(14.08, 11.02, 14.52, 10.76);
    p.quadraticBezierTo(14.95, 10.50, 15.48, 10.50);
    p.moveTo(9.71, 14.04);
    p.quadraticBezierTo(10.03, 14.04, 10.29, 14.20);
    p.quadraticBezierTo(10.55, 14.36, 10.71, 14.63);
    p.quadraticBezierTo(10.87, 14.90, 10.87, 15.21);
    p.quadraticBezierTo(10.87, 15.70, 10.53, 16.03);
    p.quadraticBezierTo(10.19, 16.37, 9.71, 16.37);
    p.quadraticBezierTo(9.40, 16.37, 9.14, 16.21);
    p.quadraticBezierTo(8.87, 16.05, 8.71, 15.79);
    p.quadraticBezierTo(8.55, 15.52, 8.55, 15.21);
    p.quadraticBezierTo(8.55, 14.90, 8.71, 14.63);
    p.quadraticBezierTo(8.86, 14.36, 9.13, 14.20);
    p.quadraticBezierTo(9.39, 14.04, 9.71, 14.04);
    p.moveTo(12.46, 16.57);
    p.quadraticBezierTo(12.88, 16.57, 13.23, 16.77);
    p.quadraticBezierTo(13.57, 16.97, 13.77, 17.31);
    p.quadraticBezierTo(13.98, 17.65, 13.98, 18.08);
    p.quadraticBezierTo(13.98, 18.50, 13.77, 18.83);
    p.quadraticBezierTo(13.57, 19.17, 13.22, 19.38);
    p.quadraticBezierTo(12.88, 19.58, 12.46, 19.58);
    p.quadraticBezierTo(12.04, 19.58, 11.69, 19.38);
    p.quadraticBezierTo(11.34, 19.18, 11.14, 18.84);
    p.quadraticBezierTo(10.94, 18.50, 10.94, 18.08);
    p.quadraticBezierTo(10.94, 17.65, 11.14, 17.31);
    p.quadraticBezierTo(11.34, 16.97, 11.69, 16.77);
    p.quadraticBezierTo(12.04, 16.57, 12.46, 16.57);
    p.moveTo(16.36, 17.72);
    p.quadraticBezierTo(16.69, 17.72, 16.96, 17.88);
    p.quadraticBezierTo(17.23, 18.04, 17.39, 18.31);
    p.quadraticBezierTo(17.55, 18.58, 17.55, 18.91);
    p.quadraticBezierTo(17.55, 19.41, 17.20, 19.75);
    p.quadraticBezierTo(16.86, 20.10, 16.36, 20.10);
    p.quadraticBezierTo(16.03, 20.10, 15.76, 19.94);
    p.quadraticBezierTo(15.49, 19.78, 15.32, 19.51);
    p.quadraticBezierTo(15.16, 19.24, 15.16, 18.91);
    p.quadraticBezierTo(15.16, 18.58, 15.32, 18.31);
    p.quadraticBezierTo(15.49, 18.04, 15.76, 17.88);
    p.quadraticBezierTo(16.03, 17.72, 16.36, 17.72);
    p.moveTo(19.74, 17.09);
    p.quadraticBezierTo(20.13, 17.09, 20.40, 17.37);
    p.quadraticBezierTo(20.68, 17.65, 20.68, 18.05);
    p.quadraticBezierTo(20.68, 18.31, 20.55, 18.52);
    p.quadraticBezierTo(20.42, 18.74, 20.21, 18.87);
    p.quadraticBezierTo(20.00, 19.00, 19.74, 19.00);
    p.quadraticBezierTo(19.34, 19.00, 19.05, 18.72);
    p.quadraticBezierTo(18.77, 18.44, 18.77, 18.05);
    p.quadraticBezierTo(18.77, 17.65, 19.05, 17.37);
    p.quadraticBezierTo(19.34, 17.09, 19.74, 17.09);
    return p;
  },
  SettingsHubGlyph.play: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(7.31, 7.71);
    p.lineTo(7.31, 22.30);
    p.quadraticBezierTo(7.31, 23.02, 7.67, 23.36);
    p.quadraticBezierTo(8.04, 23.70, 8.53, 23.70);
    p.quadraticBezierTo(8.96, 23.70, 9.40, 23.46);
    p.lineTo(21.66, 16.25);
    p.quadraticBezierTo(22.23, 15.92, 22.46, 15.65);
    p.quadraticBezierTo(22.69, 15.38, 22.69, 15.00);
    p.quadraticBezierTo(22.69, 14.63, 22.46, 14.35);
    p.quadraticBezierTo(22.23, 14.08, 21.66, 13.75);
    p.lineTo(9.40, 6.55);
    p.quadraticBezierTo(8.96, 6.30, 8.53, 6.30);
    p.quadraticBezierTo(8.04, 6.30, 7.67, 6.64);
    p.quadraticBezierTo(7.31, 6.98, 7.31, 7.71);
    return p;
  },
  SettingsHubGlyph.personCircle: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    p.moveTo(15.00, 7.42);
    p.quadraticBezierTo(16.04, 7.42, 17.03, 7.69);
    p.quadraticBezierTo(18.02, 7.97, 18.88, 8.48);
    p.quadraticBezierTo(19.74, 8.99, 20.39, 9.69);
    p.quadraticBezierTo(19.92, 10.44, 19.10, 10.98);
    p.quadraticBezierTo(18.28, 11.52, 17.22, 11.80);
    p.quadraticBezierTo(16.17, 12.09, 15.00, 12.09);
    p.quadraticBezierTo(13.81, 12.09, 12.75, 11.80);
    p.quadraticBezierTo(11.70, 11.51, 10.88, 10.97);
    p.quadraticBezierTo(10.07, 10.43, 9.60, 9.69);
    p.quadraticBezierTo(10.25, 8.99, 11.12, 8.48);
    p.quadraticBezierTo(11.98, 7.97, 12.97, 7.69);
    p.quadraticBezierTo(13.95, 7.42, 15.00, 7.42);
    p.moveTo(15.00, 13.55);
    p.quadraticBezierTo(15.82, 13.55, 16.49, 13.98);
    p.quadraticBezierTo(17.16, 14.41, 17.55, 15.14);
    p.quadraticBezierTo(17.94, 15.88, 17.94, 16.81);
    p.quadraticBezierTo(17.94, 17.68, 17.55, 18.40);
    p.quadraticBezierTo(17.15, 19.12, 16.49, 19.55);
    p.quadraticBezierTo(15.82, 19.99, 15.00, 19.99);
    p.quadraticBezierTo(14.18, 19.99, 13.50, 19.55);
    p.quadraticBezierTo(12.83, 19.12, 12.44, 18.40);
    p.quadraticBezierTo(12.04, 17.68, 12.05, 16.81);
    p.quadraticBezierTo(12.05, 15.88, 12.44, 15.15);
    p.quadraticBezierTo(12.83, 14.42, 13.50, 13.99);
    p.quadraticBezierTo(14.17, 13.56, 15.00, 13.55);
    return p;
  },
  SettingsHubGlyph.internalDrive: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(12.80, 10.87);
    p.quadraticBezierTo(12.80, 10.70, 12.92, 10.58);
    p.quadraticBezierTo(13.04, 10.46, 13.21, 10.46);
    p.quadraticBezierTo(13.38, 10.46, 13.50, 10.58);
    p.quadraticBezierTo(13.61, 10.70, 13.61, 10.87);
    p.lineTo(13.61, 12.47);
    p.quadraticBezierTo(13.61, 12.64, 13.50, 12.76);
    p.quadraticBezierTo(13.38, 12.87, 13.21, 12.87);
    p.quadraticBezierTo(13.04, 12.87, 12.92, 12.76);
    p.quadraticBezierTo(12.80, 12.64, 12.80, 12.47);
    p.moveTo(14.59, 10.87);
    p.quadraticBezierTo(14.59, 10.70, 14.71, 10.58);
    p.quadraticBezierTo(14.83, 10.46, 15.00, 10.46);
    p.quadraticBezierTo(15.17, 10.46, 15.29, 10.58);
    p.quadraticBezierTo(15.41, 10.70, 15.41, 10.87);
    p.lineTo(15.41, 12.47);
    p.quadraticBezierTo(15.41, 12.64, 15.29, 12.76);
    p.quadraticBezierTo(15.17, 12.87, 15.00, 12.87);
    p.quadraticBezierTo(14.83, 12.87, 14.71, 12.76);
    p.quadraticBezierTo(14.59, 12.64, 14.59, 12.47);
    p.moveTo(16.38, 10.87);
    p.quadraticBezierTo(16.38, 10.70, 16.50, 10.58);
    p.quadraticBezierTo(16.62, 10.46, 16.79, 10.46);
    p.quadraticBezierTo(16.96, 10.46, 17.08, 10.58);
    p.quadraticBezierTo(17.19, 10.70, 17.19, 10.87);
    p.lineTo(17.19, 12.47);
    p.quadraticBezierTo(17.19, 12.64, 17.08, 12.76);
    p.quadraticBezierTo(16.96, 12.87, 16.79, 12.87);
    p.quadraticBezierTo(16.62, 12.87, 16.50, 12.76);
    p.quadraticBezierTo(16.38, 12.64, 16.38, 12.47);
    p.moveTo(18.17, 10.87);
    p.quadraticBezierTo(18.17, 10.70, 18.29, 10.58);
    p.quadraticBezierTo(18.41, 10.46, 18.58, 10.46);
    p.quadraticBezierTo(18.75, 10.46, 18.87, 10.58);
    p.quadraticBezierTo(18.99, 10.70, 18.99, 10.87);
    p.lineTo(18.99, 12.47);
    p.quadraticBezierTo(18.99, 12.64, 18.87, 12.76);
    p.quadraticBezierTo(18.75, 12.87, 18.58, 12.87);
    p.quadraticBezierTo(18.41, 12.87, 18.29, 12.76);
    p.quadraticBezierTo(18.17, 12.64, 18.17, 12.47);
    p.moveTo(19.97, 10.87);
    p.quadraticBezierTo(19.97, 10.70, 20.08, 10.58);
    p.quadraticBezierTo(20.20, 10.46, 20.38, 10.46);
    p.quadraticBezierTo(20.54, 10.46, 20.66, 10.58);
    p.quadraticBezierTo(20.77, 10.70, 20.77, 10.87);
    p.lineTo(20.77, 12.47);
    p.quadraticBezierTo(20.77, 12.64, 20.66, 12.76);
    p.quadraticBezierTo(20.54, 12.87, 20.38, 12.87);
    p.quadraticBezierTo(20.20, 12.87, 20.08, 12.76);
    p.quadraticBezierTo(19.97, 12.64, 19.97, 12.47);
    p.moveTo(9.27, 8.71);
    p.quadraticBezierTo(8.41, 8.71, 7.74, 9.09);
    p.quadraticBezierTo(7.07, 9.46, 6.68, 10.13);
    p.quadraticBezierTo(6.30, 10.80, 6.30, 11.66);
    p.quadraticBezierTo(6.30, 12.52, 6.68, 13.19);
    p.quadraticBezierTo(7.07, 13.86, 7.74, 14.24);
    p.quadraticBezierTo(8.41, 14.62, 9.27, 14.62);
    p.lineTo(20.73, 14.62);
    p.quadraticBezierTo(21.59, 14.62, 22.26, 14.24);
    p.quadraticBezierTo(22.93, 13.86, 23.32, 13.19);
    p.quadraticBezierTo(23.70, 12.52, 23.70, 11.66);
    p.quadraticBezierTo(23.70, 10.80, 23.32, 10.13);
    p.quadraticBezierTo(22.93, 9.46, 22.26, 9.09);
    p.quadraticBezierTo(21.59, 8.71, 20.73, 8.71);
    p.moveTo(9.27, 15.56);
    p.quadraticBezierTo(8.75, 15.56, 8.27, 15.45);
    p.quadraticBezierTo(7.79, 15.33, 7.37, 15.11);
    p.lineTo(9.30, 19.61);
    p.quadraticBezierTo(9.64, 20.43, 10.33, 20.86);
    p.quadraticBezierTo(11.01, 21.29, 11.94, 21.29);
    p.lineTo(18.06, 21.29);
    p.quadraticBezierTo(18.99, 21.29, 19.67, 20.86);
    p.quadraticBezierTo(20.36, 20.43, 20.70, 19.61);
    p.lineTo(22.62, 15.11);
    p.quadraticBezierTo(22.21, 15.33, 21.73, 15.45);
    p.quadraticBezierTo(21.25, 15.56, 20.73, 15.56);
    return p;
  },
  SettingsHubGlyph.history: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(10.37, 14.12);
    p.lineTo(14.99, 14.12);
    p.quadraticBezierTo(15.21, 14.12, 15.36, 14.27);
    p.quadraticBezierTo(15.51, 14.42, 15.51, 14.64);
    p.lineTo(15.51, 20.60);
    p.quadraticBezierTo(15.51, 20.81, 15.36, 20.96);
    p.quadraticBezierTo(15.21, 21.12, 14.99, 21.12);
    p.quadraticBezierTo(14.78, 21.12, 14.63, 20.96);
    p.quadraticBezierTo(14.48, 20.81, 14.48, 20.60);
    p.lineTo(14.48, 15.16);
    p.lineTo(10.37, 15.16);
    p.quadraticBezierTo(10.15, 15.16, 10.01, 15.01);
    p.quadraticBezierTo(9.86, 14.86, 9.86, 14.64);
    p.quadraticBezierTo(9.86, 14.42, 10.01, 14.27);
    p.quadraticBezierTo(10.15, 14.12, 10.37, 14.12);
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    return p;
  },
  SettingsHubGlyph.download: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(22.62, 22.60);
    p.quadraticBezierTo(23.08, 22.15, 23.31, 21.57);
    p.quadraticBezierTo(23.54, 20.99, 23.62, 20.28);
    p.quadraticBezierTo(23.70, 19.57, 23.70, 18.72);
    p.lineTo(23.70, 11.29);
    p.quadraticBezierTo(23.70, 10.44, 23.62, 9.73);
    p.quadraticBezierTo(23.54, 9.02, 23.31, 8.44);
    p.quadraticBezierTo(23.08, 7.86, 22.62, 7.40);
    p.quadraticBezierTo(22.16, 6.94, 21.57, 6.70);
    p.quadraticBezierTo(20.99, 6.47, 20.27, 6.39);
    p.quadraticBezierTo(19.56, 6.30, 18.71, 6.30);
    p.lineTo(11.29, 6.30);
    p.quadraticBezierTo(10.44, 6.30, 9.73, 6.39);
    p.quadraticBezierTo(9.01, 6.47, 8.43, 6.70);
    p.quadraticBezierTo(7.85, 6.94, 7.38, 7.40);
    p.quadraticBezierTo(6.92, 7.86, 6.69, 8.44);
    p.quadraticBezierTo(6.46, 9.01, 6.38, 9.73);
    p.quadraticBezierTo(6.30, 10.44, 6.30, 11.29);
    p.lineTo(6.30, 18.76);
    p.quadraticBezierTo(6.30, 20.00, 6.50, 20.96);
    p.quadraticBezierTo(6.70, 21.91, 7.39, 22.60);
    p.quadraticBezierTo(8.08, 23.29, 9.04, 23.50);
    p.quadraticBezierTo(10.01, 23.70, 11.24, 23.70);
    p.lineTo(18.71, 23.70);
    p.quadraticBezierTo(19.56, 23.70, 20.27, 23.62);
    p.quadraticBezierTo(20.99, 23.54, 21.57, 23.30);
    p.quadraticBezierTo(22.16, 23.06, 22.62, 22.60);
    p.moveTo(14.99, 10.09);
    p.quadraticBezierTo(15.13, 10.09, 15.24, 10.14);
    p.quadraticBezierTo(15.36, 10.19, 15.48, 10.32);
    p.lineTo(18.73, 13.48);
    p.quadraticBezierTo(18.83, 13.58, 18.88, 13.68);
    p.quadraticBezierTo(18.93, 13.79, 18.93, 13.92);
    p.quadraticBezierTo(18.93, 14.18, 18.75, 14.35);
    p.quadraticBezierTo(18.57, 14.52, 18.32, 14.52);
    p.quadraticBezierTo(18.03, 14.52, 17.86, 14.31);
    p.lineTo(16.25, 12.63);
    p.lineTo(15.62, 11.97);
    p.lineTo(15.67, 13.41);
    p.lineTo(15.67, 19.26);
    p.quadraticBezierTo(15.67, 19.52, 15.47, 19.72);
    p.quadraticBezierTo(15.27, 19.91, 14.99, 19.91);
    p.quadraticBezierTo(14.72, 19.91, 14.52, 19.72);
    p.quadraticBezierTo(14.33, 19.52, 14.33, 19.26);
    p.lineTo(14.33, 13.41);
    p.lineTo(14.37, 11.96);
    p.lineTo(13.74, 12.63);
    p.lineTo(12.12, 14.31);
    p.quadraticBezierTo(11.95, 14.52, 11.65, 14.52);
    p.quadraticBezierTo(11.40, 14.52, 11.22, 14.35);
    p.quadraticBezierTo(11.05, 14.18, 11.05, 13.92);
    p.quadraticBezierTo(11.05, 13.79, 11.11, 13.68);
    p.quadraticBezierTo(11.16, 13.58, 11.25, 13.48);
    p.lineTo(14.51, 10.32);
    p.quadraticBezierTo(14.64, 10.19, 14.75, 10.14);
    p.quadraticBezierTo(14.87, 10.09, 14.99, 10.09);
    return p;
  },
  SettingsHubGlyph.downloadCircle: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    p.moveTo(15.00, 10.57);
    p.quadraticBezierTo(15.12, 10.57, 15.23, 10.62);
    p.quadraticBezierTo(15.33, 10.66, 15.44, 10.78);
    p.lineTo(18.37, 13.63);
    p.quadraticBezierTo(18.46, 13.71, 18.50, 13.81);
    p.quadraticBezierTo(18.55, 13.91, 18.55, 14.03);
    p.quadraticBezierTo(18.55, 14.26, 18.39, 14.41);
    p.quadraticBezierTo(18.23, 14.56, 18.00, 14.56);
    p.quadraticBezierTo(17.74, 14.56, 17.59, 14.38);
    p.lineTo(16.13, 12.86);
    p.lineTo(15.56, 12.26);
    p.lineTo(15.61, 13.56);
    p.lineTo(15.61, 18.83);
    p.quadraticBezierTo(15.61, 19.07, 15.43, 19.24);
    p.quadraticBezierTo(15.25, 19.42, 15.00, 19.42);
    p.quadraticBezierTo(14.76, 19.42, 14.58, 19.24);
    p.quadraticBezierTo(14.40, 19.07, 14.40, 18.83);
    p.lineTo(14.40, 13.56);
    p.lineTo(14.44, 12.26);
    p.lineTo(13.87, 12.86);
    p.lineTo(12.42, 14.38);
    p.quadraticBezierTo(12.26, 14.56, 12.00, 14.56);
    p.quadraticBezierTo(11.76, 14.56, 11.61, 14.41);
    p.quadraticBezierTo(11.46, 14.26, 11.46, 14.03);
    p.quadraticBezierTo(11.46, 13.91, 11.50, 13.81);
    p.quadraticBezierTo(11.55, 13.71, 11.64, 13.63);
    p.lineTo(14.57, 10.78);
    p.quadraticBezierTo(14.68, 10.66, 14.79, 10.62);
    p.quadraticBezierTo(14.89, 10.57, 15.00, 10.57);
    return p;
  },
  SettingsHubGlyph.downloadTray: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(16.80, 18.85);
    p.lineTo(18.20, 18.85);
    p.quadraticBezierTo(18.82, 18.85, 19.22, 18.74);
    p.quadraticBezierTo(19.61, 18.64, 19.92, 18.36);
    p.quadraticBezierTo(20.24, 18.08, 20.62, 17.57);
    p.lineTo(23.32, 13.95);
    p.quadraticBezierTo(23.46, 13.76, 23.54, 13.58);
    p.quadraticBezierTo(23.63, 13.41, 23.66, 13.20);
    p.quadraticBezierTo(23.70, 12.98, 23.70, 12.69);
    p.lineTo(23.70, 8.62);
    p.quadraticBezierTo(23.70, 7.52, 23.14, 6.96);
    p.quadraticBezierTo(22.57, 6.40, 21.46, 6.40);
    p.lineTo(8.53, 6.40);
    p.quadraticBezierTo(7.43, 6.40, 6.86, 6.96);
    p.quadraticBezierTo(6.30, 7.52, 6.30, 8.62);
    p.lineTo(6.30, 12.69);
    p.quadraticBezierTo(6.30, 12.98, 6.34, 13.20);
    p.quadraticBezierTo(6.37, 13.41, 6.46, 13.58);
    p.quadraticBezierTo(6.54, 13.76, 6.68, 13.95);
    p.lineTo(9.38, 17.57);
    p.quadraticBezierTo(9.76, 18.08, 10.07, 18.36);
    p.quadraticBezierTo(10.39, 18.64, 10.78, 18.74);
    p.quadraticBezierTo(11.18, 18.85, 11.80, 18.85);
    p.lineTo(13.20, 18.85);
    p.lineTo(13.20, 17.96);
    p.lineTo(11.71, 17.96);
    p.quadraticBezierTo(11.29, 17.96, 10.96, 17.81);
    p.quadraticBezierTo(10.64, 17.67, 10.38, 17.31);
    p.lineTo(7.51, 13.44);
    p.quadraticBezierTo(7.43, 13.33, 7.47, 13.22);
    p.quadraticBezierTo(7.51, 13.11, 7.66, 13.11);
    p.lineTo(12.58, 13.11);
    p.quadraticBezierTo(12.85, 13.11, 12.98, 12.94);
    p.quadraticBezierTo(13.12, 12.77, 13.12, 12.54);
    p.lineTo(13.12, 12.51);
    p.quadraticBezierTo(13.12, 12.02, 13.35, 11.58);
    p.quadraticBezierTo(13.59, 11.14, 14.01, 10.86);
    p.quadraticBezierTo(14.43, 10.58, 15.00, 10.58);
    p.quadraticBezierTo(15.56, 10.58, 15.99, 10.86);
    p.quadraticBezierTo(16.41, 11.14, 16.65, 11.58);
    p.quadraticBezierTo(16.88, 12.02, 16.88, 12.51);
    p.lineTo(16.88, 12.54);
    p.quadraticBezierTo(16.88, 12.77, 17.02, 12.94);
    p.quadraticBezierTo(17.15, 13.11, 17.42, 13.11);
    p.lineTo(22.33, 13.11);
    p.quadraticBezierTo(22.49, 13.11, 22.53, 13.22);
    p.quadraticBezierTo(22.56, 13.33, 22.49, 13.44);
    p.lineTo(19.62, 17.31);
    p.quadraticBezierTo(19.36, 17.67, 19.04, 17.81);
    p.quadraticBezierTo(18.71, 17.96, 18.29, 17.96);
    p.lineTo(16.80, 17.96);
    p.moveTo(15.00, 23.60);
    p.quadraticBezierTo(15.20, 23.60, 15.35, 23.45);
    p.quadraticBezierTo(15.50, 23.30, 15.50, 23.11);
    p.lineTo(15.50, 15.98);
    p.lineTo(15.47, 14.89);
    p.lineTo(15.92, 15.36);
    p.lineTo(17.16, 16.67);
    p.quadraticBezierTo(17.30, 16.83, 17.51, 16.83);
    p.quadraticBezierTo(17.70, 16.83, 17.84, 16.70);
    p.quadraticBezierTo(17.97, 16.57, 17.97, 16.38);
    p.quadraticBezierTo(17.97, 16.20, 17.82, 16.05);
    p.lineTo(15.36, 13.66);
    p.quadraticBezierTo(15.27, 13.56, 15.18, 13.53);
    p.quadraticBezierTo(15.10, 13.49, 15.00, 13.49);
    p.quadraticBezierTo(14.90, 13.49, 14.82, 13.53);
    p.quadraticBezierTo(14.73, 13.56, 14.63, 13.66);
    p.lineTo(12.17, 16.05);
    p.quadraticBezierTo(12.03, 16.20, 12.03, 16.38);
    p.quadraticBezierTo(12.03, 16.57, 12.15, 16.70);
    p.quadraticBezierTo(12.28, 16.83, 12.48, 16.83);
    p.quadraticBezierTo(12.69, 16.83, 12.83, 16.67);
    p.lineTo(14.08, 15.36);
    p.lineTo(14.53, 14.89);
    p.lineTo(14.49, 15.98);
    p.lineTo(14.49, 23.11);
    p.quadraticBezierTo(14.49, 23.30, 14.64, 23.45);
    p.quadraticBezierTo(14.79, 23.60, 15.00, 23.60);
    return p;
  },
  SettingsHubGlyph.modules: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(6.30, 15.00);
    p.quadraticBezierTo(6.30, 15.62, 6.56, 16.04);
    p.quadraticBezierTo(6.81, 16.47, 7.24, 16.69);
    p.quadraticBezierTo(7.66, 16.91, 8.15, 16.91);
    p.quadraticBezierTo(8.46, 16.91, 8.72, 16.82);
    p.quadraticBezierTo(8.98, 16.73, 9.28, 16.54);
    p.quadraticBezierTo(9.53, 16.38, 9.69, 16.46);
    p.quadraticBezierTo(9.86, 16.53, 9.86, 16.75);
    p.lineTo(9.86, 19.04);
    p.quadraticBezierTo(9.86, 19.85, 10.30, 20.28);
    p.quadraticBezierTo(10.74, 20.72, 11.56, 20.72);
    p.lineTo(13.26, 20.72);
    p.quadraticBezierTo(13.47, 20.72, 13.55, 20.55);
    p.quadraticBezierTo(13.62, 20.39, 13.47, 20.14);
    p.quadraticBezierTo(13.27, 19.84, 13.18, 19.58);
    p.quadraticBezierTo(13.09, 19.32, 13.09, 19.00);
    p.quadraticBezierTo(13.09, 18.52, 13.31, 18.09);
    p.quadraticBezierTo(13.53, 17.67, 13.96, 17.41);
    p.quadraticBezierTo(14.38, 17.16, 15.00, 17.16);
    p.quadraticBezierTo(15.62, 17.16, 16.04, 17.41);
    p.quadraticBezierTo(16.47, 17.67, 16.69, 18.09);
    p.quadraticBezierTo(16.91, 18.52, 16.91, 19.00);
    p.quadraticBezierTo(16.91, 19.32, 16.82, 19.58);
    p.quadraticBezierTo(16.73, 19.84, 16.53, 20.14);
    p.quadraticBezierTo(16.38, 20.39, 16.45, 20.55);
    p.quadraticBezierTo(16.53, 20.72, 16.74, 20.72);
    p.lineTo(18.44, 20.72);
    p.quadraticBezierTo(19.27, 20.72, 19.71, 20.28);
    p.quadraticBezierTo(20.14, 19.85, 20.14, 19.04);
    p.lineTo(20.14, 16.75);
    p.quadraticBezierTo(20.14, 16.53, 20.31, 16.46);
    p.quadraticBezierTo(20.47, 16.38, 20.72, 16.54);
    p.quadraticBezierTo(21.02, 16.73, 21.28, 16.82);
    p.quadraticBezierTo(21.54, 16.91, 21.85, 16.91);
    p.quadraticBezierTo(22.34, 16.91, 22.76, 16.69);
    p.quadraticBezierTo(23.19, 16.47, 23.44, 16.04);
    p.quadraticBezierTo(23.70, 15.62, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 14.39, 23.44, 13.96);
    p.quadraticBezierTo(23.19, 13.53, 22.76, 13.31);
    p.quadraticBezierTo(22.34, 13.09, 21.85, 13.09);
    p.quadraticBezierTo(21.54, 13.09, 21.28, 13.18);
    p.quadraticBezierTo(21.02, 13.27, 20.72, 13.47);
    p.quadraticBezierTo(20.47, 13.62, 20.31, 13.55);
    p.quadraticBezierTo(20.14, 13.47, 20.14, 13.26);
    p.lineTo(20.14, 10.96);
    p.quadraticBezierTo(20.14, 10.14, 19.71, 9.71);
    p.quadraticBezierTo(19.27, 9.28, 18.44, 9.28);
    p.lineTo(16.74, 9.28);
    p.quadraticBezierTo(16.53, 9.28, 16.45, 9.45);
    p.quadraticBezierTo(16.38, 9.61, 16.53, 9.86);
    p.quadraticBezierTo(16.73, 10.16, 16.82, 10.42);
    p.quadraticBezierTo(16.91, 10.68, 16.91, 11.00);
    p.quadraticBezierTo(16.91, 11.48, 16.69, 11.90);
    p.quadraticBezierTo(16.47, 12.32, 16.04, 12.58);
    p.quadraticBezierTo(15.62, 12.84, 15.00, 12.84);
    p.quadraticBezierTo(14.38, 12.84, 13.96, 12.58);
    p.quadraticBezierTo(13.53, 12.32, 13.31, 11.90);
    p.quadraticBezierTo(13.09, 11.48, 13.09, 11.00);
    p.quadraticBezierTo(13.09, 10.68, 13.18, 10.42);
    p.quadraticBezierTo(13.27, 10.16, 13.47, 9.86);
    p.quadraticBezierTo(13.62, 9.61, 13.55, 9.45);
    p.quadraticBezierTo(13.47, 9.28, 13.26, 9.28);
    p.lineTo(11.56, 9.28);
    p.quadraticBezierTo(10.74, 9.28, 10.30, 9.71);
    p.quadraticBezierTo(9.86, 10.14, 9.86, 10.96);
    p.lineTo(9.86, 13.26);
    p.quadraticBezierTo(9.86, 13.47, 9.69, 13.55);
    p.quadraticBezierTo(9.53, 13.62, 9.28, 13.47);
    p.quadraticBezierTo(8.98, 13.27, 8.72, 13.18);
    p.quadraticBezierTo(8.46, 13.09, 8.15, 13.09);
    p.quadraticBezierTo(7.66, 13.09, 7.24, 13.31);
    p.quadraticBezierTo(6.81, 13.53, 6.56, 13.96);
    p.quadraticBezierTo(6.30, 14.39, 6.30, 15.00);
    return p;
  },
  SettingsHubGlyph.diagnostics: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(11.89, 13.65);
    p.lineTo(7.03, 18.51);
    p.quadraticBezierTo(6.30, 19.23, 6.31, 20.01);
    p.quadraticBezierTo(6.31, 20.80, 7.03, 21.52);
    p.lineTo(8.01, 22.50);
    p.quadraticBezierTo(8.74, 23.22, 9.52, 23.23);
    p.quadraticBezierTo(10.30, 23.23, 11.03, 22.50);
    p.lineTo(16.26, 17.26);
    p.moveTo(11.50, 16.68);
    p.quadraticBezierTo(11.58, 16.59, 11.70, 16.59);
    p.quadraticBezierTo(11.81, 16.60, 11.89, 16.68);
    p.quadraticBezierTo(11.97, 16.76, 11.97, 16.86);
    p.quadraticBezierTo(11.97, 16.97, 11.89, 17.06);
    p.lineTo(8.94, 20.00);
    p.quadraticBezierTo(8.87, 20.07, 8.75, 20.08);
    p.quadraticBezierTo(8.64, 20.08, 8.56, 20.00);
    p.quadraticBezierTo(8.49, 19.92, 8.48, 19.80);
    p.quadraticBezierTo(8.48, 19.69, 8.56, 19.61);
    p.moveTo(12.47, 17.64);
    p.quadraticBezierTo(12.55, 17.55, 12.67, 17.55);
    p.quadraticBezierTo(12.79, 17.56, 12.85, 17.64);
    p.quadraticBezierTo(12.94, 17.73, 12.94, 17.84);
    p.quadraticBezierTo(12.94, 17.95, 12.86, 18.03);
    p.lineTo(9.91, 20.96);
    p.quadraticBezierTo(9.83, 21.05, 9.72, 21.04);
    p.quadraticBezierTo(9.61, 21.04, 9.53, 20.96);
    p.quadraticBezierTo(9.45, 20.88, 9.45, 20.78);
    p.quadraticBezierTo(9.45, 20.67, 9.53, 20.59);
    p.moveTo(21.95, 6.70);
    p.quadraticBezierTo(21.84, 6.60, 21.71, 6.60);
    p.quadraticBezierTo(21.58, 6.61, 21.43, 6.70);
    p.lineTo(19.00, 8.11);
    p.quadraticBezierTo(18.82, 8.21, 18.72, 8.36);
    p.quadraticBezierTo(18.62, 8.52, 18.61, 8.68);
    p.lineTo(18.56, 9.47);
    p.lineTo(14.77, 13.25);
    p.lineTo(16.22, 14.80);
    p.lineTo(20.05, 10.97);
    p.lineTo(20.84, 10.92);
    p.quadraticBezierTo(21.22, 10.90, 21.42, 10.54);
    p.lineTo(22.83, 8.11);
    p.quadraticBezierTo(22.91, 7.95, 22.92, 7.82);
    p.quadraticBezierTo(22.93, 7.69, 22.83, 7.59);
    p.moveTo(7.40, 7.36);
    p.quadraticBezierTo(6.77, 7.99, 6.56, 8.73);
    p.quadraticBezierTo(6.35, 9.46, 6.56, 10.19);
    p.quadraticBezierTo(6.76, 10.92, 7.38, 11.54);
    p.quadraticBezierTo(7.73, 11.88, 8.10, 12.13);
    p.quadraticBezierTo(8.46, 12.38, 8.88, 12.60);
    p.quadraticBezierTo(9.31, 12.83, 9.81, 13.10);
    p.quadraticBezierTo(10.31, 13.37, 10.93, 13.76);
    p.quadraticBezierTo(11.55, 14.15, 12.30, 14.72);
    p.quadraticBezierTo(13.06, 15.28, 13.99, 16.10);
    p.quadraticBezierTo(14.92, 16.92, 16.05, 18.06);
    p.lineTo(16.62, 17.49);
    p.quadraticBezierTo(15.39, 16.26, 14.42, 15.41);
    p.quadraticBezierTo(13.46, 14.55, 12.70, 13.98);
    p.quadraticBezierTo(11.95, 13.40, 11.37, 13.03);
    p.quadraticBezierTo(10.78, 12.66, 10.32, 12.41);
    p.quadraticBezierTo(9.86, 12.16, 9.47, 11.95);
    p.quadraticBezierTo(9.09, 11.74, 8.73, 11.50);
    p.quadraticBezierTo(8.38, 11.25, 8.01, 10.88);
    p.quadraticBezierTo(7.37, 10.24, 7.37, 9.45);
    p.quadraticBezierTo(7.37, 8.67, 8.03, 8.00);
    p.quadraticBezierTo(8.69, 7.34, 9.48, 7.34);
    p.quadraticBezierTo(10.27, 7.35, 10.91, 7.98);
    p.quadraticBezierTo(11.28, 8.36, 11.52, 8.71);
    p.quadraticBezierTo(11.77, 9.07, 11.98, 9.45);
    p.quadraticBezierTo(12.18, 9.84, 12.43, 10.29);
    p.quadraticBezierTo(12.68, 10.75, 13.06, 11.34);
    p.quadraticBezierTo(13.43, 11.92, 14.00, 12.68);
    p.quadraticBezierTo(14.58, 13.43, 15.43, 14.40);
    p.quadraticBezierTo(16.29, 15.36, 17.52, 16.60);
    p.lineTo(18.09, 16.02);
    p.quadraticBezierTo(16.94, 14.89, 16.13, 13.96);
    p.quadraticBezierTo(15.31, 13.04, 14.74, 12.28);
    p.quadraticBezierTo(14.17, 11.52, 13.79, 10.91);
    p.quadraticBezierTo(13.40, 10.29, 13.13, 9.78);
    p.quadraticBezierTo(12.86, 9.28, 12.63, 8.86);
    p.quadraticBezierTo(12.40, 8.44, 12.15, 8.07);
    p.quadraticBezierTo(11.90, 7.70, 11.56, 7.35);
    p.quadraticBezierTo(10.95, 6.73, 10.21, 6.53);
    p.quadraticBezierTo(9.48, 6.33, 8.75, 6.54);
    p.quadraticBezierTo(8.02, 6.74, 7.40, 7.36);
    p.moveTo(16.59, 16.57);
    p.quadraticBezierTo(15.98, 17.19, 15.67, 17.96);
    p.quadraticBezierTo(15.35, 18.72, 15.34, 19.53);
    p.quadraticBezierTo(15.33, 20.34, 15.62, 21.10);
    p.quadraticBezierTo(15.91, 21.86, 16.51, 22.45);
    p.quadraticBezierTo(17.00, 22.94, 17.60, 23.23);
    p.quadraticBezierTo(18.20, 23.51, 18.86, 23.59);
    p.quadraticBezierTo(19.51, 23.67, 20.18, 23.54);
    p.quadraticBezierTo(20.84, 23.41, 21.45, 23.07);
    p.lineTo(20.82, 22.44);
    p.quadraticBezierTo(20.20, 22.74, 19.53, 22.77);
    p.quadraticBezierTo(18.86, 22.81, 18.23, 22.58);
    p.quadraticBezierTo(17.60, 22.34, 17.11, 21.86);
    p.quadraticBezierTo(16.63, 21.39, 16.40, 20.78);
    p.quadraticBezierTo(16.17, 20.18, 16.18, 19.54);
    p.quadraticBezierTo(16.19, 18.89, 16.45, 18.28);
    p.quadraticBezierTo(16.70, 17.67, 17.20, 17.17);
    p.quadraticBezierTo(17.70, 16.68, 18.31, 16.43);
    p.quadraticBezierTo(18.92, 16.17, 19.56, 16.16);
    p.quadraticBezierTo(20.21, 16.14, 20.81, 16.37);
    p.quadraticBezierTo(21.41, 16.60, 21.88, 17.08);
    p.quadraticBezierTo(22.37, 17.57, 22.60, 18.19);
    p.quadraticBezierTo(22.83, 18.82, 22.80, 19.50);
    p.quadraticBezierTo(22.77, 20.18, 22.47, 20.81);
    p.lineTo(23.10, 21.43);
    p.quadraticBezierTo(23.44, 20.82, 23.57, 20.15);
    p.quadraticBezierTo(23.70, 19.49, 23.62, 18.83);
    p.quadraticBezierTo(23.54, 18.17, 23.26, 17.57);
    p.quadraticBezierTo(22.97, 16.97, 22.48, 16.48);
    p.quadraticBezierTo(21.88, 15.89, 21.12, 15.59);
    p.quadraticBezierTo(20.37, 15.30, 19.56, 15.31);
    p.quadraticBezierTo(18.74, 15.32, 17.98, 15.64);
    p.quadraticBezierTo(17.21, 15.96, 16.59, 16.57);
    p.moveTo(18.85, 19.86);
    p.quadraticBezierTo(18.44, 20.27, 18.43, 20.73);
    p.quadraticBezierTo(18.42, 21.19, 18.82, 21.59);
    p.lineTo(20.38, 23.15);
    p.lineTo(20.96, 22.58);
    p.lineTo(19.50, 21.12);
    p.quadraticBezierTo(19.14, 20.77, 19.52, 20.38);
    p.lineTo(20.41, 19.48);
    p.quadraticBezierTo(20.78, 19.11, 21.15, 19.48);
    p.lineTo(22.60, 20.93);
    p.lineTo(23.17, 20.36);
    p.lineTo(21.61, 18.79);
    p.quadraticBezierTo(21.22, 18.40, 20.76, 18.41);
    p.quadraticBezierTo(20.29, 18.42, 19.89, 18.82);
    p.moveTo(9.45, 8.51);
    p.quadraticBezierTo(9.08, 8.51, 8.82, 8.77);
    p.quadraticBezierTo(8.56, 9.03, 8.56, 9.40);
    p.quadraticBezierTo(8.56, 9.77, 8.82, 10.03);
    p.quadraticBezierTo(9.08, 10.29, 9.45, 10.29);
    p.quadraticBezierTo(9.82, 10.29, 10.08, 10.03);
    p.quadraticBezierTo(10.34, 9.77, 10.34, 9.40);
    p.quadraticBezierTo(10.34, 9.03, 10.08, 8.77);
    p.quadraticBezierTo(9.82, 8.51, 9.45, 8.51);
    return p;
  },
  SettingsHubGlyph.sources: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    p.moveTo(10.70, 10.88);
    p.quadraticBezierTo(11.51, 10.07, 12.47, 10.14);
    p.quadraticBezierTo(13.43, 10.20, 14.35, 11.12);
    p.lineTo(15.78, 12.55);
    p.quadraticBezierTo(16.72, 13.48, 16.79, 14.45);
    p.quadraticBezierTo(16.85, 15.41, 16.04, 16.22);
    p.quadraticBezierTo(15.79, 16.47, 15.53, 16.63);
    p.quadraticBezierTo(15.28, 16.78, 15.06, 16.81);
    p.quadraticBezierTo(14.90, 16.69, 14.72, 16.49);
    p.quadraticBezierTo(14.54, 16.29, 14.45, 16.07);
    p.quadraticBezierTo(14.76, 16.05, 15.01, 15.94);
    p.quadraticBezierTo(15.26, 15.82, 15.46, 15.64);
    p.quadraticBezierTo(15.98, 15.11, 15.91, 14.45);
    p.quadraticBezierTo(15.84, 13.78, 15.18, 13.13);
    p.lineTo(13.77, 11.72);
    p.quadraticBezierTo(13.13, 11.08, 12.48, 11.02);
    p.quadraticBezierTo(11.82, 10.96, 11.30, 11.48);
    p.quadraticBezierTo(10.76, 12.00, 10.82, 12.66);
    p.quadraticBezierTo(10.88, 13.31, 11.53, 13.95);
    p.lineTo(12.58, 15.00);
    p.quadraticBezierTo(12.53, 15.16, 12.51, 15.35);
    p.quadraticBezierTo(12.49, 15.55, 12.51, 15.76);
    p.quadraticBezierTo(12.53, 15.98, 12.61, 16.19);
    p.lineTo(10.94, 14.53);
    p.quadraticBezierTo(10.01, 13.61, 9.95, 12.65);
    p.quadraticBezierTo(9.89, 11.68, 10.70, 10.88);
    p.moveTo(18.98, 19.17);
    p.quadraticBezierTo(18.18, 19.97, 17.21, 19.91);
    p.quadraticBezierTo(16.25, 19.85, 15.33, 18.92);
    p.lineTo(13.89, 17.49);
    p.quadraticBezierTo(12.96, 16.57, 12.89, 15.60);
    p.quadraticBezierTo(12.83, 14.63, 13.64, 13.83);
    p.quadraticBezierTo(13.89, 13.57, 14.15, 13.42);
    p.quadraticBezierTo(14.40, 13.27, 14.62, 13.23);
    p.quadraticBezierTo(14.78, 13.35, 14.96, 13.55);
    p.quadraticBezierTo(15.14, 13.75, 15.23, 13.97);
    p.quadraticBezierTo(14.92, 14.00, 14.67, 14.11);
    p.quadraticBezierTo(14.42, 14.22, 14.23, 14.41);
    p.quadraticBezierTo(13.70, 14.94, 13.77, 15.60);
    p.quadraticBezierTo(13.83, 16.27, 14.50, 16.91);
    p.lineTo(15.91, 18.33);
    p.quadraticBezierTo(16.55, 18.96, 17.21, 19.03);
    p.quadraticBezierTo(17.86, 19.09, 18.38, 18.56);
    p.quadraticBezierTo(18.92, 18.04, 18.86, 17.38);
    p.quadraticBezierTo(18.81, 16.73, 18.15, 16.09);
    p.lineTo(17.10, 15.04);
    p.quadraticBezierTo(17.16, 14.89, 17.18, 14.69);
    p.quadraticBezierTo(17.19, 14.50, 17.17, 14.28);
    p.quadraticBezierTo(17.15, 14.07, 17.08, 13.86);
    p.lineTo(18.75, 15.52);
    p.quadraticBezierTo(19.67, 16.44, 19.73, 17.40);
    p.quadraticBezierTo(19.79, 18.36, 18.98, 19.17);
    return p;
  },
  SettingsHubGlyph.proxy: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(20.04, 18.20);
    p.quadraticBezierTo(19.67, 18.19, 19.39, 18.47);
    p.quadraticBezierTo(19.12, 18.74, 19.12, 19.11);
    p.quadraticBezierTo(19.12, 19.49, 19.39, 19.76);
    p.quadraticBezierTo(19.67, 20.03, 20.04, 20.03);
    p.quadraticBezierTo(20.41, 20.03, 20.68, 19.76);
    p.quadraticBezierTo(20.94, 19.49, 20.94, 19.11);
    p.quadraticBezierTo(20.94, 18.74, 20.68, 18.47);
    p.quadraticBezierTo(20.41, 18.21, 20.04, 18.20);
    p.moveTo(20.04, 14.09);
    p.quadraticBezierTo(19.67, 14.08, 19.39, 14.36);
    p.quadraticBezierTo(19.12, 14.64, 19.12, 15.01);
    p.quadraticBezierTo(19.12, 15.38, 19.39, 15.66);
    p.quadraticBezierTo(19.67, 15.93, 20.04, 15.93);
    p.quadraticBezierTo(20.41, 15.93, 20.68, 15.66);
    p.quadraticBezierTo(20.94, 15.38, 20.94, 15.01);
    p.quadraticBezierTo(20.94, 14.64, 20.68, 14.37);
    p.quadraticBezierTo(20.41, 14.10, 20.04, 14.09);
    p.moveTo(20.04, 9.99);
    p.quadraticBezierTo(19.67, 9.98, 19.39, 10.25);
    p.quadraticBezierTo(19.12, 10.53, 19.12, 10.90);
    p.quadraticBezierTo(19.12, 11.28, 19.39, 11.55);
    p.quadraticBezierTo(19.67, 11.83, 20.04, 11.83);
    p.quadraticBezierTo(20.41, 11.83, 20.68, 11.55);
    p.quadraticBezierTo(20.94, 11.28, 20.94, 10.90);
    p.quadraticBezierTo(20.94, 10.53, 20.68, 10.26);
    p.quadraticBezierTo(20.41, 10.00, 20.04, 9.99);
    p.moveTo(23.15, 16.58);
    p.lineTo(6.88, 16.58);
    p.lineTo(6.88, 17.54);
    p.lineTo(23.15, 17.54);
    p.moveTo(23.15, 12.44);
    p.lineTo(6.88, 12.44);
    p.lineTo(6.88, 13.40);
    p.lineTo(23.15, 13.40);
    p.moveTo(8.53, 8.25);
    p.quadraticBezierTo(7.43, 8.25, 6.86, 8.80);
    p.quadraticBezierTo(6.30, 9.36, 6.30, 10.46);
    p.lineTo(6.30, 19.53);
    p.quadraticBezierTo(6.30, 20.64, 6.86, 21.19);
    p.quadraticBezierTo(7.43, 21.75, 8.53, 21.75);
    p.lineTo(21.46, 21.75);
    p.quadraticBezierTo(22.57, 21.75, 23.14, 21.19);
    p.quadraticBezierTo(23.70, 20.63, 23.70, 19.53);
    p.lineTo(23.70, 10.46);
    p.quadraticBezierTo(23.70, 9.36, 23.14, 8.81);
    p.quadraticBezierTo(22.57, 8.25, 21.46, 8.25);
    p.moveTo(8.56, 9.27);
    p.lineTo(21.44, 9.27);
    p.quadraticBezierTo(22.03, 9.27, 22.36, 9.58);
    p.quadraticBezierTo(22.68, 9.90, 22.68, 10.52);
    p.lineTo(22.68, 19.48);
    p.quadraticBezierTo(22.68, 20.10, 22.36, 20.42);
    p.quadraticBezierTo(22.03, 20.73, 21.44, 20.73);
    p.lineTo(8.56, 20.73);
    p.quadraticBezierTo(7.95, 20.73, 7.64, 20.42);
    p.quadraticBezierTo(7.32, 20.10, 7.32, 19.48);
    p.lineTo(7.32, 10.52);
    p.quadraticBezierTo(7.32, 9.90, 7.64, 9.58);
    p.quadraticBezierTo(7.95, 9.27, 8.56, 9.27);
    return p;
  },
  SettingsHubGlyph.about: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    p.moveTo(13.43, 10.09);
    p.lineTo(17.04, 10.09);
    p.quadraticBezierTo(17.28, 10.09, 17.44, 10.24);
    p.quadraticBezierTo(17.60, 10.39, 17.60, 10.63);
    p.quadraticBezierTo(17.60, 10.86, 17.44, 11.02);
    p.quadraticBezierTo(17.28, 11.18, 17.04, 11.18);
    p.lineTo(15.84, 11.18);
    p.lineTo(15.84, 15.95);
    p.quadraticBezierTo(15.84, 16.25, 15.69, 16.44);
    p.quadraticBezierTo(15.54, 16.63, 15.24, 16.63);
    p.lineTo(13.56, 16.63);
    p.quadraticBezierTo(13.33, 16.63, 13.17, 16.47);
    p.quadraticBezierTo(13.01, 16.31, 13.01, 16.09);
    p.quadraticBezierTo(13.01, 15.84, 13.17, 15.69);
    p.quadraticBezierTo(13.33, 15.54, 13.56, 15.54);
    p.lineTo(14.63, 15.54);
    p.lineTo(14.63, 11.18);
    p.lineTo(13.43, 11.18);
    p.quadraticBezierTo(13.19, 11.18, 13.03, 11.02);
    p.quadraticBezierTo(12.87, 10.86, 12.87, 10.63);
    p.quadraticBezierTo(12.87, 10.39, 13.03, 10.24);
    p.quadraticBezierTo(13.19, 10.09, 13.43, 10.09);
    p.moveTo(14.94, 18.18);
    p.quadraticBezierTo(15.23, 18.18, 15.46, 18.32);
    p.quadraticBezierTo(15.70, 18.46, 15.84, 18.69);
    p.quadraticBezierTo(15.98, 18.93, 15.98, 19.22);
    p.quadraticBezierTo(15.98, 19.66, 15.68, 19.97);
    p.quadraticBezierTo(15.38, 20.27, 14.94, 20.27);
    p.quadraticBezierTo(14.50, 20.27, 14.20, 19.97);
    p.quadraticBezierTo(13.89, 19.66, 13.89, 19.22);
    p.quadraticBezierTo(13.89, 18.93, 14.03, 18.69);
    p.quadraticBezierTo(14.18, 18.46, 14.41, 18.32);
    p.quadraticBezierTo(14.65, 18.18, 14.94, 18.18);
    return p;
  },
  SettingsHubGlyph.speed: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(15.00, 6.30);
    p.quadraticBezierTo(13.56, 6.30, 12.26, 6.74);
    p.quadraticBezierTo(10.96, 7.18, 9.87, 7.98);
    p.quadraticBezierTo(8.78, 8.78, 7.98, 9.87);
    p.quadraticBezierTo(7.18, 10.96, 6.74, 12.26);
    p.quadraticBezierTo(6.30, 13.56, 6.30, 15.00);
    p.quadraticBezierTo(6.30, 16.44, 6.74, 17.74);
    p.quadraticBezierTo(7.18, 19.04, 7.98, 20.13);
    p.quadraticBezierTo(8.78, 21.22, 9.87, 22.02);
    p.quadraticBezierTo(10.96, 22.82, 12.26, 23.26);
    p.quadraticBezierTo(13.56, 23.70, 15.00, 23.70);
    p.quadraticBezierTo(16.44, 23.70, 17.74, 23.26);
    p.quadraticBezierTo(19.04, 22.82, 20.13, 22.02);
    p.quadraticBezierTo(21.22, 21.22, 22.02, 20.13);
    p.quadraticBezierTo(22.82, 19.04, 23.26, 17.74);
    p.quadraticBezierTo(23.70, 16.44, 23.70, 15.00);
    p.quadraticBezierTo(23.70, 13.56, 23.26, 12.26);
    p.quadraticBezierTo(22.82, 10.96, 22.02, 9.87);
    p.quadraticBezierTo(21.22, 8.78, 20.13, 7.98);
    p.quadraticBezierTo(19.04, 7.18, 17.74, 6.74);
    p.quadraticBezierTo(16.44, 6.30, 15.00, 6.30);
    p.moveTo(11.11, 14.36);
    p.quadraticBezierTo(11.11, 14.21, 11.22, 14.11);
    p.quadraticBezierTo(11.32, 14.01, 11.48, 14.01);
    p.lineTo(14.53, 14.01);
    p.lineTo(12.89, 9.62);
    p.quadraticBezierTo(12.79, 9.36, 12.91, 9.20);
    p.quadraticBezierTo(13.02, 9.03, 13.22, 9.03);
    p.quadraticBezierTo(13.43, 9.03, 13.59, 9.24);
    p.lineTo(18.52, 15.42);
    p.quadraticBezierTo(18.66, 15.58, 18.66, 15.74);
    p.quadraticBezierTo(18.66, 15.90, 18.55, 16.00);
    p.quadraticBezierTo(18.44, 16.09, 18.28, 16.09);
    p.lineTo(15.24, 16.09);
    p.lineTo(16.87, 20.48);
    p.quadraticBezierTo(16.97, 20.75, 16.86, 20.91);
    p.quadraticBezierTo(16.75, 21.07, 16.54, 21.07);
    p.quadraticBezierTo(16.34, 21.08, 16.17, 20.87);
    p.lineTo(11.25, 14.69);
    p.quadraticBezierTo(11.11, 14.52, 11.11, 14.36);
    return p;
  },
  SettingsHubGlyph.folder: () {
    final p = Path()..fillType = PathFillType.nonZero;
    p.moveTo(6.30, 10.31);
    p.lineTo(6.30, 16.73);
    p.lineTo(23.70, 16.73);
    p.lineTo(23.70, 10.31);
    p.quadraticBezierTo(23.70, 9.18, 23.14, 8.59);
    p.quadraticBezierTo(22.58, 8.01, 21.55, 8.01);
    p.lineTo(8.63, 8.01);
    p.quadraticBezierTo(7.47, 8.01, 6.89, 8.59);
    p.quadraticBezierTo(6.30, 9.17, 6.30, 10.31);
    p.moveTo(6.30, 17.61);
    p.lineTo(6.30, 19.80);
    p.quadraticBezierTo(6.30, 20.90, 6.83, 21.44);
    p.quadraticBezierTo(7.36, 21.99, 8.34, 21.99);
    p.lineTo(10.54, 21.99);
    p.quadraticBezierTo(10.92, 21.99, 11.20, 21.94);
    p.quadraticBezierTo(11.48, 21.89, 11.71, 21.77);
    p.quadraticBezierTo(11.94, 21.64, 12.19, 21.42);
    p.lineTo(12.64, 21.03);
    p.quadraticBezierTo(12.94, 20.77, 13.22, 20.67);
    p.quadraticBezierTo(13.49, 20.57, 13.91, 20.57);
    p.lineTo(21.37, 20.57);
    p.quadraticBezierTo(22.53, 20.57, 23.11, 19.99);
    p.quadraticBezierTo(23.70, 19.41, 23.70, 18.26);
    p.lineTo(23.70, 17.61);
    return p;
  },
};

/// 用 Apple SF Symbols 官方矢量轮廓绘制白色实心符号，nonZero 保留内部镂空。
class _HubSymbolPainter extends CustomPainter {
  const _HubSymbolPainter(this.glyph, this.color, this.scale);

  final SettingsHubGlyph glyph;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _glyphBuilders[glyph]?.call();
    if (path == null) return;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HubSymbolPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.scale != scale;
}
