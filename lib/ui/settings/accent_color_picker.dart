import 'package:flutter/material.dart';

import '../../local_store.dart';
import '../../theme_color.dart';
import 'settings_rows.dart';

/// 设置页「重点色」那一行的副标题：素白（默认）/ 预设名 / 自定义 #RRGGBB。
String accentColorLabel(LocalStore store) {
  switch (store.accentMode) {
    case 'neutral':
      return '素白（默认）';
    case 'custom':
      final color = store.accentColor ?? const Color(0xFFFF664F);
      return '自定义  #${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    default:
      return ThemeColor.byName(store.accentMode)?.label ?? '暖橙';
  }
}

/// 打开「重点色」选择面板：7 个预设（素白 + 六色）+ 自定义 HSV 取色。
Future<void> showAccentColorSheet(BuildContext context, LocalStore store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccentPickerSheet(store: store),
  );
}

class _AccentPickerSheet extends StatefulWidget {
  const _AccentPickerSheet({required this.store});

  final LocalStore store;

  @override
  State<_AccentPickerSheet> createState() => _AccentPickerSheetState();
}

class _AccentPickerSheetState extends State<_AccentPickerSheet> {
  late HSVColor _hsv;

  @override
  void initState() {
    super.initState();
    final current = widget.store.accentColor ?? const Color(0xFFFF664F);
    _hsv = HSVColor.fromColor(current);
  }

  Future<void> _apply(String mode, {int? custom}) async {
    final navigator = Navigator.of(context);
    await saveSetting(context, () async {
      if (mode == 'custom') {
        await widget.store.setAccentCustom(custom ?? _hsv.toColor().toARGB32());
      } else {
        await widget.store.setAccentMode(mode);
      }
    });
    if (mounted) navigator.pop();
  }

  void _pickSv(Offset p, Size s) {
    final sat = (p.dx / s.width).clamp(0.0, 1.0);
    final val = (1.0 - p.dy / s.height).clamp(0.0, 1.0);
    setState(() => _hsv = _hsv.withSaturation(sat).withValue(val));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final current = _hsv.toColor();
    final hex =
        '#${(current.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '重点色',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              '开关、进度条、选中态、主按钮会跟着变色；不选则保持素白（默认黑玻璃）',
              style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Swatch(
                  label: '素白',
                  color: null,
                  selected: widget.store.accentMode == 'neutral',
                  onTap: () => _apply('neutral'),
                ),
                for (final item in ThemeColor.values)
                  _Swatch(
                    label: item.label,
                    color: Color(item.seed),
                    selected: widget.store.accentMode == item.name,
                    onTap: () => _apply(item.name),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '自定义',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const Spacer(),
                Text(
                  hex,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: current,
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () => _apply('custom', custom: current.toARGB32()),
                  child: const Text('应用'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 148,
                width: double.infinity,
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (d) => _pickSv(
                      d.localPosition,
                      Size(constraints.maxWidth, 148),
                    ),
                    onPanUpdate: (d) => _pickSv(
                      d.localPosition,
                      Size(constraints.maxWidth, 148),
                    ),
                    child: CustomPaint(painter: _SvPainter(_hsv.hue)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 26,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  void pick(double dx) {
                    final t = (dx / constraints.maxWidth).clamp(0.0, 1.0);
                    setState(() => _hsv = _hsv.withHue(t * 359.999));
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (d) => pick(d.localPosition.dx),
                    onPanUpdate: (d) => pick(d.localPosition.dx),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 5,
                          height: 14,
                          child: CustomPaint(painter: _HuePainter()),
                        ),
                        Positioned(
                          left: (_hsv.hue / 359.999) * constraints.maxWidth - 9,
                          top: 2,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: current,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black38,
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final c = color;
    final checkDark = c == null || c.computeLuminance() > 0.6;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 48,
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: c == null
                      ? const [Color(0xFFF1F1F4), Color(0xFFC2C2CA)]
                      : [Color.lerp(c, Colors.white, 0.18)!, c],
                ),
                border: Border.all(
                  color: selected
                      ? colors.onSurface
                      : Colors.white.withValues(alpha: 0.16),
                  width: selected ? 2.4 : 1.2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: (c ?? Colors.white).withValues(alpha: 0.32),
                          blurRadius: 9,
                        ),
                      ]
                    : null,
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 20,
                      color: checkDark ? Colors.black87 : Colors.white,
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: selected ? colors.onSurface : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 饱和度(左白→右纯色) × 明度(上亮→下黑) 二维取色面板。
class _SvPainter extends CustomPainter {
  const _SvPainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [Colors.white, base],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _SvPainter oldDelegate) =>
      oldDelegate.hue != hue;
}

/// 色相彩虹条。
class _HuePainter extends CustomPainter {
  const _HuePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final colors = [
      for (var i = 0; i <= 6; i++)
        HSVColor.fromAHSV(1, (i * 60) % 360.0, 1, 1).toColor(),
    ];
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
      Paint()..shader = LinearGradient(colors: colors).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
