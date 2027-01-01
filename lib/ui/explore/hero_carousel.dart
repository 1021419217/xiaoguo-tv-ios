import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../cover_shape.dart';
import '../../models.dart';
import '../theme/hero_ambience.dart';
import '../theme/motion.dart';
import '../widgets/cover_image.dart';
import '../widgets/stretch_pill.dart';

/// 首页顶部的「大海报」：把当前分类最靠前的几部剧做成可横滑的轮播。
///
/// 版式照 iDuanJu 的 PosterHero 来：整卡铺一层模糊封面做底、向页面底色压暗，
/// 前景是竖版封面 + 标题 + 标签 + 查看详情，右下角页码点，6 秒自动翻页。
/// 卡片内的横滑由 PageView 自己吃下（翻封面），外层的分类横滑用
/// `reservedTop` 把这一块让出来，两者互不抢手势。
/// 同时把当前海报写进 [HeroAmbience]，由 DshBackdrop 全屏模糊渲染。
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({
    super.key,
    required this.items,
    required this.onOpen,
    this.height = 196,
    this.active = true,
  });

  final List<Drama> items;
  final ValueChanged<Drama> onOpen;
  final double height;

  /// 只有当前可见分类页的轮播才写全局氛围来源。
  /// PageView 会预构建相邻分类页，若相邻页也写 HeroAmbience，
  /// 横滑时会互相覆盖导致背景闪烁、全树重建、分类滑动掉帧。
  final bool active;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final _pages = PageController();
  Timer? _auto;
  int _index = 0;

  /// 本轮播实例写入氛围来源的海报 id，dispose 时只清自己写过的那张，
  /// 避免分类横滑时旧页销毁把新页刚设置的氛围清掉（clear→set 抖动/闪烁）。
  String? _ambienceId;

  @override
  void initState() {
    super.initState();
    _syncAmbience();
    _restartAuto();
  }

  @override
  void didUpdateWidget(HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.items.isEmpty ? '' : oldWidget.items.first.id;
    final after = widget.items.isEmpty ? '' : widget.items.first.id;
    // 热重载过渡期旧 widget 可能还没有 active 字段（null），按非激活处理。
    final becameActive = oldWidget.active != true && widget.active;
    if (before == after && !becameActive) return;
    if (before != after) {
      _index = 0;
      if (_pages.hasClients) _pages.jumpToPage(0);
      _restartAuto();
    }
    _syncAmbience();
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    // 仅在「首页大海报」被关闭（items 变空）时清掉氛围来源；
    // 分类横滑时旧页销毁不清氛围，直接由新分类的 HeroCarousel 覆盖，
    // 避免 clear→set 造成背景闪一下、全树重建两次。
    if (widget.items.isEmpty &&
        _ambienceId != null &&
        HeroAmbience.current.value?.id == _ambienceId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        HeroAmbience.clear();
      });
    }
    super.dispose();
  }

  /// 帧后同步当前海报，避免在 build/initState 里 notifyListeners 触发
  ///「setState() or markNeedsBuild() called during build」。
  void _syncAmbience() {
    if (!widget.active || widget.items.isEmpty) return;
    final item = widget.items[_index.clamp(0, widget.items.length - 1)];
    if (HeroAmbience.current.value?.id != item.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.items.isEmpty) return;
        final current = widget.items[_index.clamp(0, widget.items.length - 1)];
        if (HeroAmbience.current.value?.id != current.id) {
          _ambienceId = current.id;
          HeroAmbience.current.value = current;
        }
      });
    }
  }


  /// 每次翻页都把计时重置，手动滑过之后仍有完整 6 秒。
  void _restartAuto() {
    _auto?.cancel();
    if (widget.items.length < 2) return;
    _auto = Timer(const Duration(seconds: 6), () {
      if (!mounted || !_pages.hasClients) return;
      final next = (_index + 1) % widget.items.length;
      unawaited(
        _pages.animateToPage(
          next,
          duration: Motion.long,
          curve: Motion.standard,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    // 热重载可能重建 HeroAmbience 单例，build 时顺手同步，避免背景停在旧色。
    _syncAmbience();
    final item = items[_index.clamp(0, items.length - 1)];
    return ValueListenableBuilder<int>(
      valueListenable: CoverShapes.revision,
      builder: (context, _, _) => SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.medium),
                child: KeyedSubtree(
                  key: ValueKey(item.id),
                  child: _backdrop(item),
                ),
              ),
              // 点开详情用 GestureDetector 包住 PageView：横向拖交给 PageView
              // 翻封面，轻点才是打开。以前上面盖一层 InkWell，把横滑全吃掉了。
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onOpen(item),
                child: PageView.builder(
                  controller: _pages,
                  itemCount: items.length,
                  onPageChanged: (index) {
                    setState(() => _index = index);
                    _syncAmbience();
                    _restartAuto();
                  },
                  itemBuilder: (context, index) => _slide(items[index]),
                ),
              ),
              if (items.length > 1)
                Positioned(
                  right: 14,
                  bottom: 4,
                  child: IgnorePointer(
                    // 深色薄纱胶囊兜底：白点落在浅色封面上时也保持可见。
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: _dots(items.length),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Size _coverSize(Drama item) {
    final measured = CoverShapes.ratioOf(item.source, item.id);
    final wide =
        measured > 1.1 ||
        (measured <= 0 && CoverShapes.isLandscape(item.source));
    if (wide) return const Size(156, 88);
    final ratio = measured > 0 ? measured.clamp(0.45, 1.1) : 2 / 3;
    const height = 164.0;
    return Size((height * ratio).clamp(78, 132), height);
  }

  Widget _backdrop(Drama item) => Stack(
    fit: StackFit.expand,
    children: [
      if (item.cover.isEmpty)
        const ColoredBox(color: Color(0xFF1A1A1C))
      else
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 34, sigmaY: 34),
          child: Transform.scale(
            scale: 1.3,
            child: Opacity(
              opacity: .72,
              child: DramaCover(
                drama: item,
                radius: 0,
                details: false,
                crop: true,
              ),
            ),
          ),
        ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x33000000), Color(0xCC000000)],
          ),
        ),
      ),
    ],
  );

  Widget _slide(Drama item) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _coverSize(item).width,
          height: _coverSize(item).height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: DramaCover(
              drama: item,
              radius: 12,
              details: false,
              crop: true,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _eyebrow(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFFFC98A),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  height: 1.24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  item.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .72),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
              const Spacer(),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final tag in _chips(item))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tag,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  String _eyebrow(Drama item) {
    if (item.badge.isNotEmpty) return item.badge;
    if (item.episodes > 0) return '共 ${item.episodes} 集';
    return '热门推荐';
  }

  List<String> _chips(Drama item) {
    final chips = <String>[];
    if (item.score.isNotEmpty) chips.add('评分 ${item.score}');
    if (item.category.isNotEmpty) chips.add(item.category);
    for (final tag in item.tags) {
      if (chips.length >= 3) break;
      if (tag.isNotEmpty && !chips.contains(tag)) chips.add(tag);
    }
    if (chips.isEmpty && item.views.isNotEmpty) chips.add('${item.views} 次观看');
    return chips.take(3).toList();
  }

  /// DawnUI Worm Dots（蠕虫指示点）：静态圆点铺底，当前页的白色指示条
  /// 像蠕虫一样在点之间爬行——前沿先奔、后沿弹簧跟上，途中被拉长再收拢。
  Widget _dots(int count) {
    const dot = 6.0, gap = 4.0, active = 14.0;
    final total = count * dot + (count - 1) * gap;
    return SizedBox(
      width: total,
      height: dot,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var index = 0; index < count; index++)
            Positioned(
              left: index * (dot + gap),
              top: 0,
              width: dot,
              height: dot,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .42),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          StretchPill(
            targetLeft: _index * (dot + gap),
            targetWidth: active,
            height: dot,
            color: Colors.white,
          ),
        ],
      ),
    );
  }
}
