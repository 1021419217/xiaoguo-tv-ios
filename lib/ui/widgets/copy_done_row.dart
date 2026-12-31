import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'focus_ring.dart';

/// DawnUI «Copy Done» 复制完成：
/// 点一下，图标上下滚动成对勾（滚动转场），稍后滚回；
/// 复制本身与提示确认由外部 [onCopy] 完成。
///
/// 键盘可达：FocusableActionDetector + 激活动作（Enter/Space 也能复制），
/// 裸 GestureDetector 会丢焦点能力。HIG 最小命中区 44×44：
/// 视觉行保持原样，外层撑出 44 透明命中区（文字垂直居中），父级行不再
/// 额外加 padding，避免密度翻倍。
class CopyDoneRow extends StatefulWidget {
  const CopyDoneRow({
    super.key,
    required this.text,
    required this.textStyle,
    required this.iconSize,
    required this.iconColor,
    required this.onCopy,
    this.doneColor,
  });

  final String text;
  final TextStyle textStyle;
  final double iconSize;
  final Color iconColor;
  final Color? doneColor;
  final Future<void> Function() onCopy;

  @override
  State<CopyDoneRow> createState() => _CopyDoneRowState();
}

class _CopyDoneRowState extends State<CopyDoneRow> {
  bool _done = false;
  bool _focused = false;
  Timer? _timer;
  final _focus = FocusNode();

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    _timer?.cancel();
    setState(() => _done = true);
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _done = false);
    });
    await widget.onCopy();
  }

  @override
  Widget build(BuildContext context) {
    final doneColor = widget.doneColor ?? widget.iconColor;
    final reduced = Motion.reduced(context);
    return FocusOutline(
      visible: focusVisible(_focused),
      radius: 8,
      child: FocusableActionDetector(
        focusNode: _focus,
        mouseCursor: SystemMouseCursors.click,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<Intent>(onInvoke: (_) => _tap()),
        },
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 6,
              children: [
                Flexible(child: Text(widget.text, style: widget.textStyle)),
                SizedBox(
                  height: widget.iconSize,
                  width: widget.iconSize,
                  child: ClipRect(
                    child: AnimatedSwitcher(
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 1),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                      child: _done
                          ? Icon(
                              Icons.check_rounded,
                              key: const ValueKey('done'),
                              size: widget.iconSize,
                              color: doneColor,
                            )
                          : Icon(
                              Icons.copy_rounded,
                              key: const ValueKey('copy'),
                              size: widget.iconSize,
                              color: widget.iconColor,
                            ),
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
