import 'package:flutter/material.dart';

/// 删除后的一条轻提示：「已xxx N 部 · 撤销」。
/// 点撤销调用 [undo]，不再弹二次确认；提示停留时间比普通吐司略长，
/// 给用户足够时间反悔。
void showUndoToast(
  BuildContext context, {
  required String message,
  required VoidCallback undo,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        content: Text(message),
        action: SnackBarAction(label: '撤销', onPressed: undo),
      ),
    );
}
