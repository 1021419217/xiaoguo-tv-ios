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

/// 打开「自定义重点色」面板：iOS 风格 10×9 网格色板 + 光谱 / 滑块 + 预设圆点。
/// sheet 背景与遮罩均不透明，杜绝弹层下方透出设置菜单的问题。
Future<void> showAccentColorSheet(BuildContext context, LocalStore store) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
    barrierColor: Colors.black.withValues(alpha: dark ? 0.80 : 0.46),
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
  int _tab = 0; // 0 网格 / 1 光谱 / 2 滑块
  final List<int> _saved = [];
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

  void _selectGrid(Color color) {
    setState(() => _hsv = HSVColor.fromColor(color));
    _apply('custom', custom: color.toARGB32());
  }

  bool _sameRgb(Color a, Color b) =>
      (a.toARGB32() & 0xFFFFFF) == (b.toARGB32() & 0xFFFFFF);

  Color get _current => _hsv.toColor();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final track = dark ? const Color(0xFF2C2C2E) : const Color(0xFFE9E9EE);
    final active = dark ? const Color(0xFF48484A) : Colors.white;
    final current = _current;

    return SafeArea(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.brush_rounded,
                  size: 22,
                  color: const Color(0xFF0A84FF),
                ),
                const SizedBox(width: 10),
                Text(
                  '自定义重点色',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    backgroundColor: track,
                    foregroundColor: muted,
                  ),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: track,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  for (final (i, label) in ['网格', '光谱', '滑块'].indexed)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _tab = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _tab == i ? active : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  _tab == i ? FontWeight.w800 : FontWeight.w600,
                              color: _tab == i ? ink : muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 344,
              child: switch (_tab) {
                0 => _grid(current),
                1 => _spectrum(context),
                _ => _sliders(ink, muted, track),
              },
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _apply('custom'),
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      color: current,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 26,
                      color: current.computeLuminance() > 0.6
                          ? Colors.black87
                          : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: SizedBox(
                    height: 70,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        _Dot(
                          color: null,
                          selected: widget.store.accentMode == 'neutral',
                          dark: dark,
                          onTap: () => _apply('neutral'),
                        ),
                        for (final item in ThemeColor.values)
                          _Dot(
                            color: accentPresetColor(item),
                            selected: widget.store.accentMode == item.name,
                            dark: dark,
                            onTap: () => _apply(item.name),
                          ),
                        for (final argb in _saved)
                          _Dot(
                            color: Color(argb),
                            selected: widget.store.accentMode == 'custom' &&
                                _sameRgb(
                                  widget.store.accentColor ?? current,
                                  Color(argb),
                                ),
                            dark: dark,
                            onTap: () => _apply('custom', custom: argb),
                          ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            final argb = current.toARGB32();
                            setState(() {
                              if (!_saved.contains(argb)) _saved.add(argb);
                            });
                            _apply('custom', custom: argb);
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: track,
                            ),
                            child: Icon(
                              Icons.add_rounded,
                              size: 22,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '点按色块或圆点即应用；开关、进度条、选中态、主按钮会跟着变色',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
          ],
        ),
      ),
    );
  }

  /// 10 列 × 9 行 iOS 风格色板：第一行灰阶（白→黑），后 8 行色相 × 深浅挡位。
  Widget _grid(Color current) => LayoutBuilder(
        builder: (context, constraints) {
          const cols = 10;
          const gap = 2.0;
          final cellW = (constraints.maxWidth - gap * (cols - 1)) / cols;
          const cellH = 36.0;
          final cells = <Widget>[];
          for (var c = 0; c < cols; c++) {
            final v = 1.0 - c / (cols - 1);
            final color = HSVColor.fromAHSV(1, 0, 0, v).toColor();
            cells.add(_cell(color, cellW, cellH, _sameRgb(color, current)));
          }
          for (var r = 0; r < 8; r++) {
            final t = r / 7;
            final sat = 1.0 - 0.72 * t;
            final val = 0.55 + 0.45 * t;
            for (var c = 0; c < cols; c++) {
              final hue = (190.0 + c * 32.2) % 360.0;
              final color = HSVColor.fromAHSV(1, hue, sat, val).toColor();
              cells.add(_cell(color, cellW, cellH, _sameRgb(color, current)));
            }
          }
          return Wrap(spacing: gap, runSpacing: gap, children: cells);
        },
      );

  Widget _cell(Color color, double w, double h, bool selected) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectGrid(color),
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: selected
                ? Border.all(color: Colors.black, width: 2.5)
                : Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
      );

  /// 光谱：饱和度 × 明度大面板 + 色相彩虹条，拖动实时预览。
  Widget _spectrum(BuildContext context) => Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (d) => _pickSv(
                    d.localPosition,
                    Size(constraints.maxWidth, constraints.maxHeight),
                  ),
                  onPanUpdate: (d) => _pickSv(
                    d.localPosition,
                    Size(constraints.maxWidth, constraints.maxHeight),
                  ),
                  child: CustomPaint(painter: _SvPainter(_hsv.hue)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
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
                            color: _current,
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
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _apply('custom'),
            child: const Text('应用当前色'),
          ),
        ],
      );

  void _pickSv(Offset p, Size s) {
    final sat = (p.dx / s.width).clamp(0.0, 1.0);
    final val = (1.0 - p.dy / s.height).clamp(0.0, 1.0);
    setState(() => _hsv = _hsv.withSaturation(sat).withValue(val));
  }

  /// 滑块：色相 / 饱和度 / 明度分别微调。
  Widget _sliders(Color ink, Color muted, Color track) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _SliderRow(
            label: '色相',
            value: _hsv.hue,
            min: 0,
            max: 359,
            activeColor: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
            trackColor: track,
            ink: ink,
            muted: muted,
            onChanged: (v) => setState(() => _hsv = _hsv.withHue(v)),
          ),
          _SliderRow(
            label: '饱和度',
            value: _hsv.saturation,
            min: 0,
            max: 1,
            activeColor: HSVColor.fromAHSV(1, _hsv.hue, 1, 0.9).toColor(),
            trackColor: track,
            ink: ink,
            muted: muted,
            onChanged: (v) => setState(() => _hsv = _hsv.withSaturation(v)),
          ),
          _SliderRow(
            label: '明度',
            value: _hsv.value,
            min: 0,
            max: 1,
            activeColor: _current,
            trackColor: track,
            ink: ink,
            muted: muted,
            onChanged: (v) => setState(() => _hsv = _hsv.withValue(v)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _apply('custom'),
            child: const Text('应用当前色'),
          ),
        ],
      );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.activeColor,
    required this.trackColor,
    required this.ink,
    required this.muted,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color activeColor;
  final Color trackColor;
  final Color ink;
  final Color muted;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink),
              ),
              const Spacer(),
              Text(
                value >= 10 ? value.round().toString() : '${(value * 100).round()}%',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: activeColor,
            inactiveColor: trackColor,
            onChanged: onChanged,
          ),
        ],
      );
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.color,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final Color? color;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = color;
    final checkDark = c == null || c.computeLuminance() > 0.6;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: c == null
                  ? const [Color(0xFFF1F1F4), Color(0xFFC2C2CA)]
                  : [Color.lerp(c, Colors.white, 0.16)!, c],
            ),
            border: Border.all(
              color: selected
                  ? (dark ? Colors.white : Colors.black)
                  : Colors.white.withValues(alpha: 0.18),
              width: selected ? 2.4 : 1.2,
            ),
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: checkDark ? Colors.black87 : Colors.white,
                )
              : null,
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
