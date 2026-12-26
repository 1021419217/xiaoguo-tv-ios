import 'package:flutter/material.dart';

/// 对齐「有个果」SettingsHubRow 的图标底块与实心符号。
/// 参考实现：30x30、圆角 8 continuous、tint.gradient、白色 15pt semibold SF Symbols。
/// Flutter 没有 SF Symbols，四个主要 *.fill 符号从参考截图逐像素提取真实轮廓，
/// 用 evenOdd 填充还原内部孔洞；其余入口沿用 Material 实心图标。
enum SettingsHubGlyph {
  palette,
  play,
  personCircle,
  internalDrive,
  other;

  static SettingsHubGlyph of(IconData? icon) {
    if (icon == null) return SettingsHubGlyph.other;
    if (icon == Icons.palette_outlined || icon == Icons.palette) {
      return SettingsHubGlyph.palette;
    }
    if (icon == Icons.play_arrow_rounded || icon == Icons.play_arrow ||
        icon == Icons.play_arrow_outlined) {
      return SettingsHubGlyph.play;
    }
    if (icon == Icons.manage_accounts_outlined || icon == Icons.manage_accounts ||
        icon == Icons.person_outline_rounded || icon == Icons.person_rounded ||
        icon == Icons.account_circle_outlined || icon == Icons.account_circle) {
      return SettingsHubGlyph.personCircle;
    }
    if (icon == Icons.folder_outlined || icon == Icons.folder_rounded ||
        icon == Icons.storage || icon == Icons.sd_storage ||
        icon == Icons.hard_drive_rounded) {
      return SettingsHubGlyph.internalDrive;
    }
    return SettingsHubGlyph.other;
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
      child: effective == SettingsHubGlyph.other
          ? Icon(icon, size: size * 15 / 30, color: foreground)
          : CustomPaint(
              painter: _HubSymbolPainter(effective, foreground, size / 30),
            ),
    );
  }
}

const Map<SettingsHubGlyph, List<List<Offset>>> _glyphPaths = {
  SettingsHubGlyph.palette: [
    const [Offset(13.67, 5.67), Offset(18.33, 5.67), Offset(21.00, 6.33), Offset(22.33, 7.00), Offset(24.33, 9.33), Offset(24.33, 12.67), Offset(20.33, 15.33), Offset(20.33, 16.33), Offset(21.33, 17.00), Offset(21.67, 18.33), Offset(21.33, 19.67), Offset(19.00, 21.33), Offset(11.33, 21.33), Offset(8.00, 19.67), Offset(6.00, 17.33), Offset(5.33, 15.33), Offset(5.33, 12.33), Offset(6.00, 10.33), Offset(9.33, 7.00)],
    const [Offset(11.67, 9.00), Offset(10.67, 9.67), Offset(10.67, 11.33), Offset(11.33, 12.00), Offset(13.00, 12.00), Offset(13.67, 11.33), Offset(13.67, 9.67), Offset(13.00, 9.00)],
    const [Offset(15.00, 14.00), Offset(13.33, 15.33), Offset(13.33, 17.67), Offset(14.67, 18.67), Offset(16.67, 18.67), Offset(18.00, 17.00), Offset(18.00, 15.67), Offset(17.00, 14.33)],
    const [Offset(16.00, 8.33), Offset(15.00, 9.00), Offset(15.00, 10.00), Offset(15.67, 10.67), Offset(17.00, 10.67), Offset(17.67, 10.00), Offset(17.67, 8.67)],
    const [Offset(8.67, 12.33), Offset(7.67, 13.00), Offset(7.67, 14.00), Offset(8.00, 14.67), Offset(9.33, 15.00), Offset(10.33, 14.00), Offset(10.33, 13.00)],
    const [Offset(20.00, 9.33), Offset(19.33, 9.67), Offset(19.33, 11.00), Offset(20.67, 11.33), Offset(21.33, 9.67)],
  ],
  SettingsHubGlyph.play: [
    const [Offset(10.67, 8.00), Offset(13.00, 8.67), Offset(13.33, 9.33), Offset(21.00, 13.33), Offset(22.33, 14.67), Offset(21.67, 16.33), Offset(11.67, 22.00), Offset(10.67, 22.00), Offset(9.67, 21.00), Offset(9.67, 9.00)],
  ],
  SettingsHubGlyph.personCircle: [
    const [Offset(13.33, 7.00), Offset(16.33, 7.00), Offset(19.00, 8.00), Offset(21.00, 9.67), Offset(22.67, 13.00), Offset(22.67, 16.67), Offset(21.33, 19.67), Offset(19.67, 21.33), Offset(16.67, 22.67), Offset(13.00, 22.67), Offset(10.67, 21.67), Offset(8.67, 20.00), Offset(7.00, 16.33), Offset(7.00, 13.33), Offset(8.00, 10.67), Offset(10.67, 8.00)],
    const [Offset(15.00, 10.00), Offset(13.00, 10.67), Offset(12.33, 11.67), Offset(12.33, 14.33), Offset(14.00, 16.00), Offset(16.33, 15.67), Offset(17.67, 13.67), Offset(17.00, 11.00)],
    const [Offset(13.33, 17.33), Offset(10.33, 19.00), Offset(12.00, 20.67), Offset(16.67, 21.00), Offset(19.33, 19.33), Offset(17.00, 17.33)],
  ],
  SettingsHubGlyph.internalDrive: [
    const [Offset(8.33, 15.33), Offset(21.67, 15.33), Offset(23.33, 16.33), Offset(24.00, 19.33), Offset(22.33, 21.67), Offset(20.67, 22.00), Offset(7.67, 21.67), Offset(6.00, 19.67), Offset(6.00, 17.67), Offset(6.67, 16.33)],
    const [Offset(11.33, 8.33), Offset(19.67, 8.67), Offset(21.00, 10.00), Offset(22.67, 14.33), Offset(7.33, 14.33), Offset(9.00, 10.00)],
    const [Offset(13.00, 17.33), Offset(12.67, 19.67), Offset(13.33, 20.00), Offset(14.00, 19.33), Offset(14.00, 18.00)],
    const [Offset(15.00, 17.33), Offset(14.33, 17.67), Offset(14.67, 20.00), Offset(15.67, 19.67), Offset(15.67, 17.67)],
    const [Offset(16.67, 17.33), Offset(16.00, 18.00), Offset(16.00, 19.33), Offset(17.00, 20.00), Offset(17.33, 17.33)],
    const [Offset(18.67, 17.33), Offset(18.00, 17.67), Offset(18.33, 20.00), Offset(19.33, 19.33), Offset(19.33, 17.67)],
    const [Offset(20.33, 17.33), Offset(19.67, 17.67), Offset(19.67, 19.67), Offset(20.67, 20.00), Offset(21.00, 17.67)],
  ],
};

/// 用参考截图逐像素提取的轮廓绘制；evenOdd 填充使内部孔洞自然露出渐变底色。
class _HubSymbolPainter extends CustomPainter {
  const _HubSymbolPainter(this.glyph, this.color, this.scale);

  final SettingsHubGlyph glyph;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final rings = _glyphPaths[glyph];
    if (rings == null) return;
    canvas.save();
    canvas.scale(scale);
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final ring in rings) {
      if (ring.isEmpty) continue;
      path.moveTo(ring.first.dx, ring.first.dy);
      for (var i = 1; i < ring.length; i++) {
        path.lineTo(ring[i].dx, ring[i].dy);
      }
      path.close();
    }
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HubSymbolPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.scale != scale;
}
