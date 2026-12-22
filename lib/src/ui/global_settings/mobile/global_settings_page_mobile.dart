import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:material_ui/material_ui.dart';

/// 手机和平板上的全局设置。鼠标操作的平台没有这一页：这几项直接排在设置页里。
class GlobalSettingsPageMobile extends StatelessWidget {
  const GlobalSettingsPageMobile({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<GlobalSettingsCubit>().state;
    final tone = AppTone.of(context);
    final items = [
      _buildUserAgent(context, state),
      _buildTestUrl(context, state),
    ];
    return Scaffold(
      body: MobileContent(child: SafeArea(
        bottom: false,
        // 标题在列表外面（和日志页、规则页同一个结构）：读屏的顺序是「返回 → 标题」，
        // 放在列表里时是反的
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 0),
              child: PageTitle(
                title: S.of(context).globalSettings,
                leading: RoundIconButton(
                  icon: CsIcons.arrowBack,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
          children: [
            // 和设置页一样：每一项是一块拼块，按下缩小，点了打开编辑
            Theme(
              data: Theme.of(context).copyWith(
                splashFactory: NoSplash.splashFactory,
                highlightColor: Colors.transparent,
                // 鼠标停在一行上、键盘焦点落在一行上都要看得出：和别的页的拼块同一个意思
                hoverColor: tone.ink.withValues(alpha: 0.05),
                focusColor: tone.sel.withValues(alpha: 0.14),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: Tiles.gap),
                    PressScale(
                      child: Material(
                        color: tone.card,
                        borderRadius: tileRadius(index: i, count: items.length),
                        clipBehavior: Clip.antiAlias,
                        // 输入框那两块：聚焦时整块一圈深蓝框，圆角和这一块的底色一样
                        child: FieldFrame(
                          radius: tileRadius(index: i, count: items.length),
                          child: items[i],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
            ),
          ],
        ),
      )),
    );
  }

  Widget _buildUserAgent(BuildContext context, GlobalSettingsState state) {
    // 「默认」语义：本项是各订阅个性化 UA 的全局回退默认值
    return _InlineField(
      key: const ValueKey('global-user-agent'),
      label: S.of(context).globalSettingsDefaultUserAgent,
      value: state.userAgent,
      hint: state.defaultUserAgent,
      onSave: context.read<GlobalSettingsCubit>().updateUserAgent,
    );
  }

  Widget _buildTestUrl(BuildContext context, GlobalSettingsState state) {
    return _InlineField(
      key: const ValueKey('global-test-url'),
      label: S.of(context).globalSettingsDefaultTestUrl,
      value: state.testUrl,
      hint: state.defaultTestUrl,
      keyboardType: TextInputType.url,
      onSave: context.read<GlobalSettingsCubit>().updateTestUrl,
    );
  }

}

/// 直接在这一块里编辑的设置项：标签在框里，空着时用灰字写出默认值。
/// 按键盘的完成键或点到别处就保存，保存后右边出现一下「已保存」。
class _InlineField extends StatefulWidget {
  const _InlineField({
    super.key,
    required this.label,
    required this.value,
    required this.hint,
    required this.onSave,
    this.keyboardType,
  });

  final String label;
  final String value;
  final String hint;
  final void Function(String) onSave;
  final TextInputType? keyboardType;

  @override
  State<_InlineField> createState() => _InlineFieldState();
}

class _InlineFieldState extends State<_InlineField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  @override
  void didUpdateWidget(_InlineField old) {
    super.didUpdateWidget(old);
    // 外面的值变了（例如保存后规整过），而且没在编辑：跟上
    if (old.value != widget.value && !_focus.hasFocus && _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  void _save() {
    final text = _controller.text.trim();
    if (text == widget.value) return;
    widget.onSave(text);
    setState(() => _saved = true);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TextField(
      controller: _controller,
      focusNode: _focus,
      keyboardType: widget.keyboardType,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _focus.unfocus(),
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        filled: false,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelText: widget.label,
        labelStyle: TextStyle(fontSize: 14, color: tone.mut),
        hintText: widget.hint,
        hintStyle: TextStyle(fontSize: 14, color: tone.mut),
        contentPadding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        suffixIcon: AnimatedOpacity(
          opacity: _saved ? 1 : 0,
          duration: Motion.fade,
          child: Semantics(
            // 只在刚保存时播报；平时这几个字是透明的，读屏不该读到
            liveRegion: _saved,
            excludeSemantics: !_saved,
            child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CsIcons.check, size: 16, color: tone.mut),
                const SizedBox(width: 4),
                Text(S.of(context).savedMark, style: TextStyle(fontSize: 11, color: tone.mut)),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}
