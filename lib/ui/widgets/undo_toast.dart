import 'package:flutter/material.dart';

/// 撤销操作里「撤销」两字的亮蓝，只做语义高亮，不铺色块。
const _undoBlue = Color(0xFF6EA8FF);

/// 删除后的一条轻提示：「已xxx N 部 · 撤销」。
/// 用深色玻璃条 + 细描边，和整体界面一致，不再用 Material 默认的亮灰块；
/// 管理态在执行后会退出，底部不会和操作栏叠在一起。
void showUndoToast(
  BuildContext context, {
  required String message,
  required VoidCallback undo,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final colors = Theme.of(context).colorScheme;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: colors.surfaceContainerHigh,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
        ),
        content: Text(
          message,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: colors.onSurface,
          ),
        ),
        action: SnackBarAction(
          label: '撤销',
          textColor: _undoBlue,
          onPressed: undo,
        ),
      ),
    );
}
