import 'package:flutter/material.dart';

import '../app_scope.dart';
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
    this.width = 220,
  });

  final List<MoreMenuAction> actions;
  final String tooltip;
  final FocusNode? focusNode;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FocusRing(
      radius: 20,
      child: IconButton(
        key: const ValueKey('more-menu'),
        tooltip: tooltip,
        focusNode: focusNode,
        onPressed: () => _open(context),
        icon: Icon(Icons.more_horiz_rounded, color: colors.onSurface),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(40),
          backgroundColor: colors.surfaceContainerHighest.withValues(alpha: .7),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .5)),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final form = AppScope.formFactorOf(context);
    Widget panel(BuildContext context) => _MorePanel(
      actions: actions,
      wide: form != FormFactor.phone,
    );
    if (form == FormFactor.phone) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        builder: panel,
      );
      return;
    }
    await showAnchoredPanel<void>(
      context: context,
      width: width,
      builder: panel,
    );
  }
}

class _MorePanel extends StatelessWidget {
  const _MorePanel({required this.actions, required this.wide});

  final List<MoreMenuAction> actions;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: wide
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
          : const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '批量操作',
              style: TextStyle(
                fontSize: wide ? 15 : 16,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 4),
          ...actions.map((action) => _MoreTile(action: action)),
        ],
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
      radius: 12,
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: action.enabled
              ? () {
                  Navigator.pop(context);
                  action.onPressed();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              spacing: 14,
              children: [
                Icon(action.icon, size: 21, color: color.withValues(alpha: action.enabled ? 1 : .4)),
                Expanded(
                  child: Text(
                    action.label,
                    style: TextStyle(
                      fontSize: 15,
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
