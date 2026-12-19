import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../cover_shape.dart';
import '../../drama_feed.dart';
import '../../models.dart';
import '../app_scope.dart';
import '../theme/motion.dart';
import 'drama_tile.dart';
import 'focus_ring.dart';
import 'motion/motion_widgets.dart';

(int, double, double) _gridLayout(
  BuildContext context,
  double width, {
  bool wide = false,
}) => switch (AppScope.formFactorOf(context)) {
  FormFactor.phone =>
    wide ? (2, 12.0, 20.0) : (3, 10.0, 22.0),
  FormFactor.television => (
    ((width + 20) / (wide ? 200 : 120)).floor().clamp(3, 8),
    20.0,
    24.0,
  ),
  FormFactor.window => (
    math.max(2, ((width + 18) / (wide ? 300 : 178)).floor()),
    18.0,
    24.0,
  ),
  FormFactor.pad => (
    (width / (wide ? 280 : 180)).floor().clamp(3, 9),
    18.0,
    22.0,
  ),
};

double dramaTileWidth(
  BuildContext context,
  double width, {
  bool wide = false,
}) {
  final (columns, spacing, _) = _gridLayout(context, width, wide: wide);
  return (width - (columns - 1) * spacing) / columns;
}

SliverGridDelegate dramaGridDelegate(
  BuildContext context,
  double width, {
  bool wide = false,
}) {
  final (columns, spacing, runSpacing) = _gridLayout(
    context,
    width,
    wide: wide,
  );
  final tile = dramaTileWidth(context, width, wide: wide);
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: spacing,
    mainAxisSpacing: runSpacing,
    mainAxisExtent: DramaTile.extentFor(context, tile, wide: wide),
  );
}

KeyEventResult wrapGridRow(int index, int columns, int count, KeyEvent event) {
  if (event is KeyUpEvent) return KeyEventResult.ignored;
  final primary = FocusManager.instance.primaryFocus;
  final last = count - 1;
  switch (event.logicalKey) {
    case LogicalKeyboardKey.arrowRight
        when index % columns == columns - 1 || index == last:
      if (index < last) primary?.nextFocus();
      return KeyEventResult.handled;
    case LogicalKeyboardKey.arrowLeft when index % columns == 0 && index > 0:
      primary?.previousFocus();
      return KeyEventResult.handled;
    default:
      return KeyEventResult.ignored;
  }
}

Map<String, int> firstIndexById<T>(List<T> items, String Function(T) idOf) {
  final first = <String, int>{};
  for (final (index, item) in items.indexed) {
    first.putIfAbsent(idOf(item), () => index);
  }
  return first;
}

double posterAspect(String source, String dramaId) {
  final ratio = CoverShapes.ratioOf(source, dramaId);
  if (ratio <= 0) return 2 / 3;
  if (ratio < 0.45) return 0.45;
  if (ratio > 2) return 2;
  return ratio;
}

/// 多列瀑布流：每列一条 SliverList，按当前累计高度贪心落位，只构建进入视口的格子。
/// 手机默认两列；电脑按可用宽度计算列数，和普通网格的列宽观感保持一致。
class PosterMasonry extends StatelessWidget {
  const PosterMasonry({
    super.key,
    required this.width,
    required this.count,
    required this.heightAt,
    required this.itemBuilder,
    this.columns = 2,
    this.spacing = 10,
    this.padding = EdgeInsets.zero,
  });

  final double width;
  final int count;
  final double Function(int index, double tileWidth) heightAt;
  final Widget Function(BuildContext context, int index, double tileWidth)
  itemBuilder;
  final int columns;
  final double spacing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final columnCount = math.max(1, columns);
    final tileWidth =
        (width - padding.horizontal - spacing * (columnCount - 1)) /
        columnCount;
    final buckets = List.generate(columnCount, (_) => <int>[]);
    final heights = List.filled(columnCount, 0.0);
    for (var index = 0; index < count; index++) {
      var target = 0;
      for (var c = 1; c < columnCount; c++) {
        if (heights[c] < heights[target]) target = c;
      }
      buckets[target].add(index);
      heights[target] += heightAt(index, tileWidth) + spacing;
    }
    Widget column(List<int> indices) => SliverList.builder(
      // 删除一条后列内索引会整体前移；给 sliver 换 key 强制重建，
      // 避免旧的 itemCount / extent 残留出空洞。
      key: ValueKey('${indices.length}:${indices.join(',')}'),
      itemCount: indices.length,
      itemBuilder: (context, position) {
        final index = indices[position];
        return Padding(
          padding: EdgeInsets.only(bottom: spacing),
          child: itemBuilder(context, index, tileWidth),
        );
      },
    );
    return SliverPadding(
      padding: padding,
      sliver: SliverCrossAxisGroup(
        slivers: [
          for (var c = 0; c < columnCount; c++) ...[
            if (c > 0)
              SliverConstrainedCrossAxis(
                maxExtent: spacing,
                sliver: SliverToBoxAdapter(child: SizedBox(width: spacing)),
              ),
            SliverCrossAxisExpanded(flex: 1, sliver: column(buckets[c])),
          ],
        ],
      ),
    );
  }
}

class DramaSliverGrid extends StatelessWidget {
  const DramaSliverGrid({
    super.key,
    required this.width,
    required this.items,
    required this.onOpen,
    this.onMore,
    this.rankOf,
    this.autofocus = false,
    this.entered,
    this.heroScope,
    this.showScore = false,
    this.exploreBlur = false,
  });
  final bool exploreBlur;
  final double width;
  final List<Drama> items;
  final ValueChanged<Drama> onOpen;
  final ValueChanged<Drama>? onMore;
  final int? Function(Drama drama)? rankOf;
  final bool autofocus;
  final Set<Object>? entered;
  final String? heroScope;
  final bool showScore;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: CoverShapes.revision,
    builder: (context, _, _) => _layout(context),
  );

  Widget _layout(BuildContext context) {
    final mixed =
        items.isNotEmpty && CoverShapes.isMixed(items.first.source);
    // 电脑/平板与手机一致：横竖封面混合的站源走瀑布流（电视保持普通网格）。
    if (AppScope.formFactorOf(context) != FormFactor.television && mixed) {
      return _masonry(context);
    }
    return _grid(context);
  }

  Widget _grid(BuildContext context) {
    final wide = items.isNotEmpty && CoverShapes.isLandscape(items.first.source);
    final (columns, _, _) = _gridLayout(context, width, wide: wide);
    final heroIndex = heroScope == null
        ? const <String, int>{}
        : firstIndexById(items, (drama) => drama.id);
    return SliverGrid.builder(
      gridDelegate: dramaGridDelegate(context, width, wide: wide),
      itemCount: items.length,
      itemBuilder: (context, index) => _cell(
        context,
        index,
        aspect: wide ? 16 / 9 : 2 / 3,
        columns: columns,
        heroIndex: heroIndex,
      ),
    );
  }

  Widget _masonry(BuildContext context) {
    final phone = AppScope.formFactorOf(context) == FormFactor.phone;
    // 手机维持两列；电脑沿用普通网格的列数（约 178 宽一列）与 18 间距。
    final columns = phone ? 2 : _gridLayout(context, width).$1;
    final spacing = phone ? 10.0 : 18.0;
    final heroIndex = heroScope == null
        ? const <String, int>{}
        : firstIndexById(items, (drama) => drama.id);
    return PosterMasonry(
      width: width,
      count: items.length,
      columns: columns,
      spacing: spacing,
      padding: EdgeInsets.symmetric(horizontal: phone ? 10 : 0),
      heightAt: (index, tileWidth) {
        final drama = items[index];
        final aspect = posterAspect(drama.source, drama.id);
        return DramaTile.extentFor(
          context,
          tileWidth,
          wide: aspect > 1.25,
        );
      },
      itemBuilder: (context, index, tileWidth) => _cell(
        context,
        index,
        aspect: posterAspect(items[index].source, items[index].id),
        columns: columns,
        heroIndex: heroIndex,
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    int index, {
    required double aspect,
    required int columns,
    required Map<String, int> heroIndex,
  }) {
    final drama = items[index];
    final tile = Focus(
      key: ValueKey(drama.id),
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) =>
          wrapGridRow(index, columns, items.length, event),
      child: DramaTile(
        drama: drama,
        aspect: aspect,
        wide: aspect > 1.25,
        rank: rankOf?.call(drama),
        autofocus: autofocus && index == 0,
        heroScope: heroIndex[drama.id] == index ? heroScope : null,
        showScore: showScore,
        exploreBlur: exploreBlur,
        onTap: () => onOpen(drama),
        onMore: onMore == null ? null : () => onMore!(drama),
      ),
    );
    final played = entered;
    if (played == null) return tile;
    return EnterOnce(
      key: ValueKey(drama.id),
      id: drama.id,
      played: played,
      index: index,
      child: tile,
    );
  }
}

class AutoLoadMore extends StatefulWidget {
  const AutoLoadMore({super.key, required this.feed, required this.child});
  final DramaFeed feed;
  final Widget child;

  @override
  State<AutoLoadMore> createState() => _AutoLoadMoreState();
}

class _AutoLoadMoreState extends State<AutoLoadMore> {
  BuildContext? _scrollable;

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_feedChanged);
  }

  @override
  void didUpdateWidget(covariant AutoLoadMore oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feed == widget.feed) return;
    oldWidget.feed.removeListener(_feedChanged);
    widget.feed.addListener(_feedChanged);
  }

  @override
  void dispose() {
    widget.feed.removeListener(_feedChanged);
    super.dispose();
  }

  void _feedChanged() {
    if (!widget.feed.canLoadMore) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scrollable = _scrollable;
      if (!mounted || scrollable == null || !scrollable.mounted) return;
      final state = scrollable.findAncestorStateOfType<ScrollableState>();
      if (state?.position case final position?
          when position.hasContentDimensions) {
        _check(position, 0, scrollable);
      }
    });
  }

  bool _check(ScrollMetrics metrics, int depth, BuildContext? context) {
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    _scrollable = context;
    final feed = widget.feed;
    if (metrics.extentAfter < 600 && feed.canLoadMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) => feed.loadMore());
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _check(
          notification.metrics,
          notification.depth,
          notification.context,
        ),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) => _check(
            notification.metrics,
            notification.depth,
            notification.context,
          ),
          child: widget.child,
        ),
      );
}

class FeedFooter extends StatelessWidget {
  const FeedFooter({super.key, required this.feed, this.onVerify});
  final DramaFeed feed;

  /// 分页失败且属于「站点要求浏览器验证」时，用这个入口替代「重试」。
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final needsVerify = onVerify != null && needsBrowserVerify(feed.error);
    return SizedBox(
      height: 72,
      child: FadeSwitcher(
        duration: Motion.short,
        child: KeyedSubtree(
          key: ValueKey(
            feed.loadingMore
                ? 0
                : feed.error.isNotEmpty
                ? 1
                : feed.hasMore
                ? 2
                : 3,
          ),
          child: Center(
            child: feed.loadingMore
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : feed.error.isNotEmpty
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          feed.error,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: caption,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FocusRing(
                        radius: 999,
                        child: TextButton(
                          onPressed: needsVerify
                              ? onVerify
                              : feed.hasMore
                              ? feed.loadMore
                              : () => feed.reload(force: true),
                          child: Text(needsVerify ? '去验证' : '重试'),
                        ),
                      ),
                    ],
                  )
                : feed.hasMore
                ? null
                : Text('已经到底了', style: caption),
          ),
        ),
      ),
    );
  }
}
