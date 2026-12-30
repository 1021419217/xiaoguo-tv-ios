import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../native_text_input.dart';
import '../app_scope.dart';
import 'letter_keyboard.dart';

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onSubmitted,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onClear,
    this.autofocus = false,
    this.height = 44,
    this.letterKeyboard = false,
    this.matches,
  });
  final String hint;
  final ValueChanged<String> onSubmitted;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final bool autofocus;
  final double height;
  final bool letterKeyboard;
  final TitleMatches? matches;

  /// 照搬 dsh-Go SearchCapsule：44 槽位、白 7% 填充、无描边（含聚焦态），
  /// 图标 20 / 清空 18，文字 14/400；有字时右侧出现清空钮，清空立即回调。
  InputDecoration _decoration(ColorScheme colors, TextEditingController? field) {
    final radius = BorderRadius.circular(height / 2);
    const capsule = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(999)),
      borderSide: BorderSide.none,
    );
    final dark = colors.brightness == Brightness.dark;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: colors.onSurfaceVariant,
      ),
      isDense: true,
      filled: true,
      fillColor: dark
          ? Colors.white.withValues(alpha: 0.07)
          : colors.onSurface.withValues(alpha: 0.05),
      contentPadding: EdgeInsets.zero,
      prefixIcon: SizedBox(
        width: 44,
        child: Icon(Icons.search_rounded, size: 20, color: colors.onSurfaceVariant),
      ),
      prefixIconConstraints: BoxConstraints.tightFor(width: 44, height: height),
      suffixIcon: field == null
          ? null
          : ValueListenableBuilder<TextEditingValue>(
              valueListenable: field,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 44)
                  : Semantics(
                      button: true,
                      label: '清空',
                      child: IconButton(
                        tooltip: '清空',
                        icon: Icon(Icons.close_rounded, size: 18, color: colors.onSurfaceVariant),
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints.tightFor(width: 44, height: height),
                        onPressed: () {
                          field.clear();
                          onChanged?.call('');
                          onClear?.call();
                        },
                      ),
                    ),
            ),
      suffixIconConstraints: BoxConstraints.tightFor(width: 44, height: height),
      border: capsule,
      enabledBorder: capsule,
      focusedBorder: capsule,
    );
  }

  @override
  Widget build(BuildContext context) {
    final decoration = _decoration(Theme.of(context).colorScheme, controller);
    final television = AppScope.of(context).television;
    return SizedBox(
      height: height,
      child:
          television &&
              (letterKeyboard ||
                  defaultTargetPlatform == TargetPlatform.android)
          ? _TelevisionSearchField(
              decoration: decoration,
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onSubmitted: onSubmitted,
              onChanged: onChanged,
              letters: letterKeyboard,
              matches: matches,
            )
          : TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              textAlignVertical: TextAlignVertical.center,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
              decoration: decoration,
            ),
    );
  }
}

class _TelevisionSearchField extends StatefulWidget {
  const _TelevisionSearchField({
    required this.decoration,
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.onSubmitted,
    required this.onChanged,
    required this.letters,
    required this.matches,
  });
  final InputDecoration decoration;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool letters;
  final TitleMatches? matches;

  @override
  State<_TelevisionSearchField> createState() => _TelevisionSearchFieldState();
}

class _TelevisionSearchFieldState extends State<_TelevisionSearchField> {
  final _ownController = TextEditingController();
  final _ownFocus = FocusNode();
  var _editing = false;

  TextEditingController get _controller => widget.controller ?? _ownController;
  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  void dispose() {
    if (_editing) NativeTextInput.stop();
    _ownController.dispose();
    _ownFocus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (!widget.letters) {
      _edit();
      return;
    }
    final text = await showLetterKeyboard(
      context,
      text: _controller.text,
      matches: widget.matches,
    );
    if (text == null || !mounted) return;
    _controller.text = text;
    widget.onSubmitted(text);
  }

  void _edit() {
    setState(() => _editing = true);
    NativeTextInput.start(
      _controller.text,
      onChanged: (text) {
        if (!mounted) return;
        _controller.text = text;
        widget.onChanged?.call(text);
      },
      onDone: (text, submit) {
        if (!mounted) return;
        setState(() => _editing = false);
        _controller.text = text;
        if (submit) widget.onSubmitted(text);
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _focus]),
    builder: (context, _) => InkWell(
      focusNode: _focus,
      autofocus: widget.autofocus,
      focusColor: Colors.transparent,
      customBorder: const StadiumBorder(),
      onTap: _open,
      child: InputDecorator(
        decoration: widget.decoration,
        isFocused: _focus.hasFocus,
        isEmpty: _controller.text.isEmpty,
        textAlignVertical: TextAlignVertical.center,
        child: Text.rich(
          TextSpan(
            text: _controller.text,
            children: [
              if (_editing)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Container(
                    width: 2,
                    height: 16,
                    margin: const EdgeInsets.only(left: 1),
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
      ),
    ),
  );
}
