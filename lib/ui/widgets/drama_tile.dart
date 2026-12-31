import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../app_scope.dart';
import '../theme/motion.dart';
import '../theme/zoom_into_route.dart';
import 'cover_image.dart';
import 'focus_ring.dart';
import 'motion/motion_widgets.dart';

const _coverRadius = 12.0;

class _PosterButton extends StatefulWidget {
  const _PosterButton({
    required this.cover,
    required this.caption,
    required this.label,
    required this.onTap,
    this.onMore,
    this.focusNode,
    this.autofocus = false,
    this.checked,
    this.aspect = 2 / 3,
  });
  final Widget cover;
  final List<Widget> caption;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool? checked;
  final double aspect;

  @override
  State<_PosterButton> createState() => _PosterButtonState();
}

class _PosterButtonState extends State<_PosterButton> {
  bool _focused = false;
  bool _hovered = false;
  bool _pressed = false;

  /// 封面的屏幕矩形：点下去时记给详情页的景深转场当起点。
  final GlobalKey _coverKey = GlobalKey();

  void _rememberOrigin() {
    final box = _coverKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      ZoomOrigin.record(box.localToGlobal(Offset.zero) & box.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = focusVisible(_focused);
    final layer = _pressed ? 0.12 : (_hovered ? 0.08 : 0.0);
    final button = InkWell(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onTap: () {
        _rememberOrigin();
        widget.onTap();
      },
      onLongPress: widget.onMore,
      onSecondaryTap: widget.onMore,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onHover: (hovered) => setState(() => _hovered = hovered),
      onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            key: _coverKey,
            aspectRatio: widget.aspect,
            child: FocusOutline(
              visible: visible,
              radius: _coverRadius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  widget.cover,
                  IgnorePointer(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_coverRadius),
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: layer),
                      ),
                    ),
                  ),
                  // 播放浮层：淡半透明圆 + 三角，表示这是可播视频，不抢视线
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.center,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0x52000000),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 24,
                            color: Color(0xE6FFFFFF),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...widget.caption,
        ],
      ),
    );
    return Semantics(
      label: widget.label,
      checked: widget.checked,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.contextMenu): ?widget.onMore,
        },
        child: AnimatedScale(
          scale: visible && AppScope.of(context).television ? 1.06 : 1,
          duration: const Duration(milliseconds: 120),
          child: button,
        ),
      ),
    );
  }
}

Widget _line(BuildContext context, String text, TextStyle style, int lines) =>
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: SizedBox(
        height:
            MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            style.height! *
            lines,
        child: Text(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );

class DramaTile extends StatelessWidget {
  const DramaTile({
    super.key,
    required this.drama,
    required this.onTap,
    this.subtitle,
    this.rank,
    this.onMore,
    this.focusNode,
    this.autofocus = false,
    this.heroScope,
    this.showScore = false,
    this.exploreBlur = false,
    this.wide = false,
    this.aspect,
  });
  final Drama drama;
  final VoidCallback onTap;
  final String? heroScope;
  final bool showScore;
  final bool exploreBlur;
  final bool wide;
  final double? aspect;
  final String? subtitle;
  final int? rank;
  final VoidCallback? onMore;
  final FocusNode? focusNode;
  final bool autofocus;

  static TextStyle titleStyle(BuildContext context) => TextStyle(
    fontSize: AppScope.of(context).television ? 15 : 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static TextStyle subtitleStyle(BuildContext context) => TextStyle(
    fontSize: AppScope.of(context).television ? 13 : 12,
    height: 1.3,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  static double extentFor(
    BuildContext context,
    double width, {
    bool wide = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final title = scaler.scale(titleStyle(context).fontSize!) * 1.3 * 2;
    final subtitle = scaler.scale(subtitleStyle(context).fontSize!) * 1.3;
    final cover = wide ? width * 9 / 16 : width * 1.5;
    return (cover + 9 + title + 4 + subtitle).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) => _PosterButton(
    cover: DramaCover(
      drama: drama,
      radius: _coverRadius,
      crop: true,
      rank: rank,
      showScore: showScore,
      exploreBlur: exploreBlur,
      heroScope: AppScope.of(context).television || !Visibility.of(context)
          ? null
          : heroScope,
    ),
    aspect: aspect ?? (wide ? 16 / 9 : 2 / 3),
    label:
        '${rank == null ? '' : '第$rank名，'}'
        '${drama.title}，${drama.episodes}集${drama.vip ? '，VIP' : ''}'
        '${showScore && drama.score.isNotEmpty ? '，评分${drama.score}' : ''}',
    onTap: onTap,
    onMore: onMore,
    focusNode: focusNode,
    autofocus: autofocus,
    caption: [
      const SizedBox(height: 9),
      _line(context, drama.title, titleStyle(context), 2),
      const SizedBox(height: 4),
      _line(context, subtitle ?? drama.category, subtitleStyle(context), 1),
    ],
  );
}

class ProgressPoster extends StatelessWidget {
  const ProgressPoster({
    super.key,
    required this.drama,
    required this.progress,
    required this.caption,
    required this.onTap,
    this.tag,
    this.onMore,
    this.focusNode,
    this.width = 100,
    this.selected,
    this.onDelete,
    this.onExport,
    this.manageStyle = false,
    this.badge,
    this.heroScope,
    this.aspect = 2 / 3,
    this.date,
  });
  final Drama drama;
  final String? heroScope;
  final double? progress;
  final String caption;
  final String? tag;
  final String? badge;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final FocusNode? focusNode;
  final double width;
  final bool? selected;

  /// 管理态单条删除（封面右上角 ×）。只有追剧/历史页传。
  final VoidCallback? onDelete;

  /// 从卡片直接导出本地视频（封面右下角 ↥）。只有下载页的已下载卡片传。
  final VoidCallback? onExport;

  /// iDuanJu 风格：勾选圈挪到左上，右上让给 ×，选中卡片描边不变。
  final bool manageStyle;
  final double aspect;
  final String? date;

  static double extentFor(
    BuildContext context,
    double width, {
    double aspect = 2 / 3,
    bool date = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final television = AppScope.of(context).television;
    final title = scaler.scale(television ? 15 : 14) * 1.3;
    final caption = scaler.scale(television ? 13 : 12) * 1.3;
    final dateLine = date ? scaler.scale(11) * 1.3 + 2 : 0.0;
    return (width / aspect + 8 + title + 2 + caption + dateLine)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final television = AppScope.of(context).television;
    return SizedBox(
      width: width,
      child: _PosterButton(
        aspect: aspect,
        cover: Stack(
          fit: StackFit.expand,
          children: [
            DramaCover(
              drama: drama,
              radius: _coverRadius,
              crop: true,
              details: false,
              heroScope:
                  television || selected != null || !Visibility.of(context)
                  ? null
                  : heroScope,
            ),
            if (tag case final tag?)
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tag,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            if (badge case final badge? when selected == null)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            if (television)
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(
                      Radius.circular(_coverRadius),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [.55, 1],
                      colors: [Colors.transparent, Color(0xB3000000)],
                    ),
                  ),
                ),
              ),
            if (progress case final progress?)
              Positioned(
                left: television ? 8 : _coverRadius,
                right: television ? 8 : _coverRadius,
                bottom: television ? 8 : 0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(television ? 2 : 1.5),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: television ? 4 : 3,
                    color: colors.primaryFixedDim,
                    backgroundColor: Colors.white.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.zero,
                    stopIndicatorColor: Colors.transparent,
                  ),
                ),
              ),
            if (selected case final selected?) ...[
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: Motion.of(context, Motion.short),
                  curve: Motion.standard,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_coverRadius),
                      border: Border.all(color: colors.primary, width: 3),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: manageStyle ? 8 : null,
                right: manageStyle ? null : 8,
                top: 8,
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.short),
                  curve: Motion.standard,
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? colors.primary
                        : Colors.black.withValues(alpha: 0.35),
                    border: selected
                        ? null
                        : Border.all(color: Colors.white, width: 2),
                  ),
                  child: ToggleIconSwitcher(
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            key: const ValueKey(true),
                            size: 18,
                            color: colors.onPrimary,
                          )
                        : const SizedBox.shrink(key: ValueKey(false)),
                  ),
                ),
              ),
            ],
            if (manageStyle && onDelete != null)
              Positioned(
                right: 0,
                top: 0,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: InkWell(
                    onTap: onDelete,
                    borderRadius: BorderRadius.circular(21),
                    child: Center(
                      child: Container(
                        // 和左上角勾选圈同尺寸 26、同圆心距边 8、同一套白描边 2px
                        // 与深底 0.35（此前叉叉用 0.5px 半透明白描边 + 更亮底色，
                        // 视觉上比左边空圈小一圈，已统一为完全相同的圆）。
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 5,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // 下载页已下载卡片：右下角「导出」按钮，不挡左上标签/右上徽标。
            // 参考首页封面播放浮层的厚重圆形质感：更大的圆形深色底 +
            // 白色描边 + 投影 + 更大图标，在深浅封面上都清晰饱满。
            if (onExport != null && selected == null)
              Positioned(
                right: 6,
                bottom: 6,
                child: Semantics(
                  button: true,
                  label: '保存到本地',
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.62),
                      shape: CircleBorder(
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                      ),
                      elevation: 3,
                      shadowColor: Colors.black.withValues(alpha: 0.55),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onExport,
                        child: const Center(
                          child: Icon(
                            Icons.ios_share_rounded,
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        label:
            '${drama.title}，${tag == null ? '' : '$tag，'}${badge == null ? '' : '$badge，'}$caption',
        checked: selected,
        onTap: onTap,
        onMore: onMore,
        focusNode: focusNode,
        caption: [
          const SizedBox(height: 8),
          _line(
            context,
            drama.title,
            TextStyle(
              fontSize: television ? 15 : 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
            1,
          ),
          const SizedBox(height: 2),
          _line(
            context,
            caption,
            TextStyle(
              fontSize: television ? 13 : 12,
              height: 1.3,
              color: colors.onSurfaceVariant,
            ),
            1,
          ),
          if (date case final value?) ...[
            const SizedBox(height: 2),
            _line(
              context,
              value,
              TextStyle(
                fontSize: 11,
                height: 1.3,
                color: colors.onSurfaceVariant,
              ),
              1,
            ),
          ],
        ],
      ),
    );
  }
}
