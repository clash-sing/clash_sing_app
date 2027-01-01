import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 设置行左边的名字和（可选的）一行说明，作为一块放进 [ListTile.title]。
///
/// [ListTile] 自己排两行（subtitle）时按基线定位，放不下最小高度就把行压矮，带说明的行和只有名字的行
/// 高度对不齐；放成一块以后两种行都按同一个最小高度，名字连同说明在行里垂直居中。
Widget settingLabel(BuildContext context, String title, Widget? note) {
  if (note == null) return Text(title);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title),
      const SizedBox(height: 1),
      DefaultTextStyle.merge(style: ListTileTheme.of(context).subtitleTextStyle, child: note),
    ],
  );
}

/// 设置页里直接在行里改的一项：名字在左边，输入框在右边。
///
/// 按回车或点到别处就保存，框里靠右出现一下「已保存」；Esc 回到原来的值。填的不能用时不保存，
/// 框变红，名字下面写原因，填的字留着接着改。
class SettingField extends StatefulWidget {
  const SettingField({
    super.key,
    required this.fieldKey,
    required this.title,
    required this.value,
    required this.width,
    required this.onSave,
    this.note,
    this.hint,
    this.normalize,
    this.invalidText,
    this.keyboardType,
    this.inputFormatters,
  });

  final Key fieldKey;
  final String title;

  /// 名字下面的一句；报错时让位给原因。
  final String? note;

  /// 现在存着的值。
  final String value;

  /// 空着时框里的灰字：会用的默认值。
  final String? hint;
  final double width;
  final ValueChanged<String> onSave;

  /// 把填的字整理成要存的样子；不能用时返回 null。不给就是去掉两头的空格。
  final String? Function(String text)? normalize;

  /// [normalize] 返回 null 时写的原因。
  final String? invalidText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<SettingField> createState() => _SettingFieldState();
}

class _SettingFieldState extends State<SettingField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _invalid = false;

  /// 保存的次数；[_savedShown] 等于它时正在显示「已保存」。
  int _saves = 0;
  int? _savedShown;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  @override
  void didUpdateWidget(SettingField old) {
    super.didUpdateWidget(old);
    // 外面的值变了，而且没在改：跟上
    if (old.value != widget.value && !_focus.hasFocus && !_invalid) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save() {
    final text = widget.normalize == null ? _controller.text.trim() : widget.normalize!(_controller.text);
    if (text == null) {
      setState(() => _invalid = true);
      return;
    }
    if (_controller.text != text) _controller.text = text;
    if (text == widget.value) return;
    widget.onSave(text);
    final id = ++_saves;
    setState(() => _savedShown = id);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted && _savedShown == id) setState(() => _savedShown = null);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    // 没有要撤的：Esc 归外面
    if (!_invalid && _controller.text == widget.value) return KeyEventResult.ignored;
    _controller.value = TextEditingValue(
      text: widget.value,
      selection: TextSelection.collapsed(offset: widget.value.length),
    );
    setState(() => _invalid = false);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final note = widget.note;
    return ListTile(
      title: settingLabel(
        context,
        widget.title,
        _invalid
            ? Semantics(
                liveRegion: true,
                child: Text(
                  widget.invalidText ?? '',
                  style: TextStyle(color: tone.bad, fontWeight: FontWeight.w600),
                ),
              )
            : (note == null ? null : Text(note)),
      ),
      trailing: SizedBox(width: widget.width, child: _buildInput(tone)),
    );
  }

  /// 盖在框里靠右的一段上，不占地方：放在框外面的话，窄窗口里名字和说明会被挤得折行，一行跟着跳。
  /// 自己带着框的底色，框里的字很长时只盖住末尾；接着改就收起来。
  Widget _buildSaved(AppTone tone) => Semantics(
    liveRegion: true,
    child: Container(
      color: DesktopLook.fill(tone),
      padding: const EdgeInsetsDirectional.only(start: 8, end: DesktopLook.textIndent),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CsIcons.check, size: 16, color: tone.mut),
          const SizedBox(width: 2),
          Text(
            S.of(context).savedMark,
            style: TextStyle(fontSize: AppType.s11, color: tone.mut),
          ),
        ],
      ),
    ),
  );

  /// 空着时灰字写的默认值放不下（窄窗口、字号调大）：鼠标停着、用键盘走进框里时看得到全文。填了自己的值就不出。
  Widget _hintTip(Widget field) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: _controller,
    // 那一行的焦点是输入框自己的：外面离它最近的 Focus 只收 Esc、拿不到焦点
    builder: (context, value, field) =>
        FullTextTip(message: value.text.isEmpty ? widget.hint ?? '' : '', focusNode: _focus, child: field!),
    child: field,
  );

  Widget _buildInput(AppTone tone) {
    final radius = PointerDensity.rowRadius;
    return Focus(
      // 只收 Esc：自己不接焦点，也不在 Tab 的顺序里
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: FieldFrame(
        radius: radius,
        error: _invalid,
        child: Container(
          height: deskExtent(context, PointerDensity.control),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: DesktopLook.fill(tone), borderRadius: radius),
          child: Stack(
            alignment: Alignment.center,
            children: [
              _hintTip(Semantics(
            label: widget.title,
            child: TextField(
              contextMenuBuilder: buildFieldMenu,
              key: widget.fieldKey,
              controller: _controller,
              focusNode: _focus,
              keyboardType: widget.keyboardType,
              inputFormatters: widget.inputFormatters,
              textInputAction: TextInputAction.done,
              // 框架默认按回车后放掉焦点：这里留着，键盘可以接着往下走
              onEditingComplete: () {},
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                if (_invalid || _savedShown != null) {
                  setState(() {
                    _invalid = false;
                    _savedShown = null;
                  });
                }
              },
              style: DesktopLook.fieldText(tone),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                hintText: widget.hint,
                hintMaxLines: 1,
                hintStyle: DesktopLook.fieldHint(tone),
                contentPadding: const EdgeInsets.symmetric(horizontal: DesktopLook.textIndent, vertical: 6),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
              )),
              PositionedDirectional(
                top: 0,
                bottom: 0,
                end: 0,
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: radius,
                    child: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                      child: _savedShown == null ? const SizedBox.shrink() : _buildSaved(tone),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
