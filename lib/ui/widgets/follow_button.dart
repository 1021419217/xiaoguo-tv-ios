import 'package:flutter/material.dart';

import '../../local_store.dart';
import '../../models.dart';
import '../theme/motion.dart';
import 'focus_ring.dart';
import 'glass_pill_button.dart';
import 'motion/motion_widgets.dart';
import 'app_snack_bar.dart';

Future<void> _toggle(BuildContext context, LocalStore store, Drama drama) =>
    store.toggleFavorite(drama).catchError((Object failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context,
            duration: Duration(milliseconds: 1400),
            content: Text('$failure'),
          ),
        );
      }
    });

Future<void> quickFollow(
  BuildContext context,
  LocalStore store,
  Drama drama,
) async {
  // 外观设置里的「长按封面追剧」开关：关闭后封面长按/右键不再快速追剧，
  // 详情页的追剧按钮（FollowPill）不受影响。
  if (!store.longPressFollow) return;
  final messenger = ScaffoldMessenger.of(context);
  final followed = store.isFavorite(drama.id);
  try {
    await store.toggleFavorite(drama);
  } catch (failure) {
    messenger.showSnackBar(
      appSnackBar(context,
        duration: Duration(milliseconds: 1400),
        content: Text('$failure'),
      ),
    );
    return;
  }
  // 紧凑浮动提示：图标 + 短文案 + 方括号撤销，宽度只包内容不铺满屏幕。
  // 标题过长时旧版「已追剧「超长标题」」会把胶囊撑到接近全宽，很难看；
  // 这里不再拼接标题，measureText 只量短文案，extraWidth 补图标宽度。
  final label = followed ? '已取消追剧' : '已加入追剧';
  final colors = Theme.of(context).colorScheme;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      appSnackBar(context,
        duration: Duration(milliseconds: 1800),
        persist: false,
        measureText: label,
        extraWidth: 26,
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              followed ? Icons.bookmark_border_rounded : Icons.bookmark_rounded,
              size: 17,
              color: colors.onSurface,
            ),
            const SizedBox(width: 9),
            Text(label),
          ],
        ),
        action: SnackBarAction(
          label: '[撤销]',
          onPressed: () => store
              .toggleFavorite(drama)
              .catchError(
                (Object failure) => messenger.showSnackBar(
                  appSnackBar(context,
                    duration: Duration(milliseconds: 1400),
                    content: Text('$failure'),
                  ),
                ),
              ),
        ),
      ),
    );
}

class FollowPill extends StatelessWidget {
  const FollowPill({
    super.key,
    required this.store,
    required this.drama,
    this.height = 40,
    this.radius,
    this.onToggled,
    this.focusNode,
  });
  final LocalStore store;
  final Drama drama;
  final double height;
  final double? radius;
  final VoidCallback? onToggled;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final followed = store.isFavorite(drama.id);
      final corner = radius ?? height / 2;
      final dark = Theme.of(context).brightness == Brightness.dark;
      // 主操作照搬 dsh-Go ActionPill 主态：深色下白底黑字、无描边、600 字重。
      return FocusRing(
        radius: corner,
        child: FilledButton.icon(
          key: const ValueKey('follow-toggle'),
          focusNode: focusNode,
          onPressed: () {
            _toggle(context, store, drama);
            onToggled?.call();
          },
          style: FilledButton.styleFrom(
            backgroundColor: dark
                ? const Color(0xFFF2F3F5)
                : const Color(0xFF26272A),
            foregroundColor: dark
                ? const Color(0xFF1C1C1E)
                : const Color(0xFFFFFFFF),
            side: BorderSide.none,
            elevation: 0,
            minimumSize: Size(0, height),
            padding: EdgeInsets.fromLTRB(height / 4, 0, height * 0.35, 0),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(corner),
            ),
            iconSize: height * 0.45,
            textStyle: TextStyle(
              fontSize: height >= 44 ? 15 : 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: ToggleIconSwitcher(
            child: Icon(
              followed ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              key: ValueKey(followed),
            ),
          ),
          label: Stack(
            alignment: Alignment.center,
            children: [
              const Visibility(
                visible: false,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Text('已追剧'),
              ),
              FadeSwitcher(
                duration: Motion.short,
                child: Text(followed ? '已追剧' : '追剧', key: ValueKey(followed)),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class FollowIcon extends StatelessWidget {
  const FollowIcon({
    super.key,
    required this.store,
    required this.drama,
    required this.color,
    required this.activeColor,
    this.size = 24,
    this.extent = 48,
  });
  final LocalStore store;
  final Drama drama;
  final Color color;
  final Color activeColor;
  final double size;
  final double extent;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final followed = store.isFavorite(drama.id);
      return Semantics(
        label: followed ? '已追剧，轻点取消' : '追剧',
        button: true,
        excludeSemantics: true,
        child: SizedBox(
          width: extent,
          height: extent,
          child: Center(
            child: DshChromeSurface(
              key: const ValueKey('follow-toggle'),
              circle: true,
              onTap: () => _toggle(context, store, drama),
              semanticLabel: followed ? '已追剧，轻点取消' : '追剧',
              child: ToggleIconSwitcher(
                child: Icon(
                  followed ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
                  key: ValueKey(followed),
                  size: size,
                  color: followed ? activeColor : color,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
