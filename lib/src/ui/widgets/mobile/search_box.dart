import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 搜索框：一颗胶囊（鼠标操作的平台上是小圆角的一条），左边放大镜，有字时右边一颗清空键。聚焦是整块一圈的深蓝框。
///
/// 用在列表很长、要按名字找的地方（节点、日志）。只管输入；筛什么由外面决定。
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
    this.onSubmitted,
    this.onArrowDown,
    this.dense = false,
  });

  /// 按鼠标的尺寸排：矮一些（[PointerDensity.control]）。
  final bool dense;

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;

  /// 按回车。
  final VoidCallback? onSubmitted;

  /// 按向下键（从搜索框走到结果里）。
  final VoidCallback? onArrowDown;

  /// 平时多高。
  static const double height = 44;

  /// 带侧栏的触控框架（平板）里多高。
  static const double shellHeight = 48;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  /// 外面没给焦点节点时自己用的那一个。
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  TextEditingController get controller => widget.controller;
  ValueChanged<String> get onChanged => widget.onChanged;

  @override
  void dispose() {
    _focus.onKeyEvent = null;
    _own?.dispose();
    super.dispose();
  }

  /// 键挂在输入框自己的焦点节点上：方向键会被输入框里面的文字编辑先拿走，挂在外面收不到。
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Esc：有字先清空；没字了再把焦点放掉。两种都不往外传（外面的 Esc 是返回上一页）
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (controller.text.isNotEmpty) {
        controller.clear();
        onChanged('');
      } else {
        node.unfocus();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown && widget.onArrowDown != null) {
      widget.onArrowDown!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final hint = widget.hint;
    final onSubmitted = widget.onSubmitted;
    _focus.onKeyEvent = _onKey;
    // 系统字号调大时跟着长高，不裁字
    final dense = widget.dense;
    final base = dense
        ? PointerDensity.control
        : touchShellOf(context)
        ? SearchBox.shellHeight
        : SearchBox.height;
    final height = dense ? deskExtent(context, base) : scaledExtent(context, base);
    // 鼠标操作的平台：输入框是小圆角（胶囊留给能按的东西）
    final radius = dense ? PointerDensity.rowRadius : BorderRadius.circular(base / 2);
    final shape = OutlineInputBorder(borderSide: BorderSide.none, borderRadius: radius);
    return FieldFrame(
      radius: radius,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          contextMenuBuilder: buildFieldMenu,
          controller: controller,
          focusNode: _focus,
          onChanged: onChanged,
          onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
          textInputAction: TextInputAction.search,
          style: dense ? DesktopLook.fieldText(tone) : const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            // 鼠标操作的平台：框画在内容面上，用那里分得开的填充色
            fillColor: isDesktopPlatform ? DesktopLook.fill(tone) : tone.card,
            hint: dense ? FieldHint(hint) : null,
            hintText: dense ? null : hint,
            hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: tone.mut),
            constraints: BoxConstraints(minHeight: height, maxHeight: height),
            contentPadding: EdgeInsets.symmetric(vertical: dense ? 7 : 12),
            // 图标从 10 起，到字 8（输入框自己在图标后面空 4）
            prefixIcon: Padding(
              padding: dense
                  ? const EdgeInsetsDirectional.only(start: DesktopLook.textIndent, end: 4)
                  : EdgeInsets.zero,
              child: Icon(CsIcons.search, size: dense ? 16 : 20, color: tone.mut),
            ),
            prefixIconConstraints: BoxConstraints(minWidth: dense ? 0 : 44, minHeight: height),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: Icon(CsIcons.close, size: dense ? 14 : 18, color: tone.mut),
                    padding: dense ? EdgeInsets.zero : null,
                    constraints: dense ? BoxConstraints.tightFor(width: 30, height: height) : null,
                    // 不压这一项的话按钮自己再撑回 48 宽
                    style: dense
                        ? IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: Size(30, height),
                            padding: EdgeInsets.zero,
                          )
                        : null,
                    tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            suffixIconConstraints: BoxConstraints(minWidth: dense ? 34 : 44, minHeight: height),
            // 只用来给底色定圆角，不画线
            border: shape,
            enabledBorder: shape,
            focusedBorder: shape,
          ),
        ),
      ),
    );
  }
}
