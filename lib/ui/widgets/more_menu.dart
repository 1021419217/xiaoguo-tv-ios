import 'package:flutter/material.dart';

import 'choice_panel.dart';
import 'focus_ring.dart';

/// 更多菜单里的一项：图标 + 文字，可选危险色与禁用态。
typedef MoreMenuAction = ({
  String label,
  IconData icon,
  VoidCallback onPressed,
  bool danger,
  bool enabled,
});

MoreMenuAction moreAction(
  String label,
  IconData icon,
  VoidCallback onPressed, {
  bool danger = false,
  bool enabled = true,
}) => (
  label: label,
  icon: icon,
  onPressed: onPressed,
  danger: danger,
  enabled: enabled,
);

/// 右上角固定的「更多」按钮：普通态与管理态都是它，
/// 批量管理、全选、清空、完成都收进这个锚定菜单里，标题不再跳变。
class MoreMenuButton extends StatelessWidget {
  const MoreMenuButton({
    super.key,
    required this.actions,
    this.tooltip = '更多',
    this.focusNode,
    this.width = 196,
  });

  final List<MoreMenuAction> actions;
  final String tooltip;
  final FocusNode? focusNode;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FocusRing(
      radius: 17,
      child: IconButton(
        key: const ValueKey('more-menu'),
        tooltip: tooltip,
        focusNode: focusNode,
        onPressed: () => _open(context),
        iconSize: 19,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.more_horiz_rounded, color: colors.onSurface),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(34),
          maximumSize: const Size.square(34),
          padding: EdgeInsets.zero,
          backgroundColor: colors.surfaceContainerHigh.withValues(alpha: .9),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
        ),
      ),
    );
  }

  /// 三端统一：贴着按钮下方、右对齐弹出的小浮层（不再用底部抽屉）。
  Future<void> _open(BuildContext context) async {
    await showAnchoredPanel<void>(
      context: context,
      width: width,
      builder: (context) => _MorePanel(actions: actions),
    );
  }
}

class _MorePanel extends StatelessWidget {
  const _MorePanel({required this.actions});

  final List<MoreMenuAction> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final action in actions) _MoreTile(action: action)],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.action});

  final MoreMenuAction action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = action.danger ? colors.error : colors.onSurface;
    return FocusRing(
      radius: 10,
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: action.enabled
              ? () {
                  Navigator.pop(context);
                  action.onPressed();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Row(
              spacing: 11,
              children: [
                Icon(
                  action.icon,
                  size: 18,
                  color: color.withValues(alpha: action.enabled ? 1 : .4),
                ),
                Expanded(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: color.withValues(alpha: action.enabled ? 1 : .4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
