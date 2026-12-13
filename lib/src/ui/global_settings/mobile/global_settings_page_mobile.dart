import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'dart:io' as io;

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class GlobalSettingsPageMobile extends StatelessWidget {
  const GlobalSettingsPageMobile({super.key, this.embedded = false});

  /// 排在设置页右边一栏里（鼠标操作的平台、窗口够宽）：没有返回键，不自己限宽。
  final bool embedded;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<GlobalSettingsCubit>().state;
    final tone = AppTone.of(context);
    final items = [
      if (io.Platform.isWindows) ...[
        _buildProxyMode(context, state),
        _buildMixedPort(context, state),
      ],
      _buildUserAgent(context, state),
      _buildTestUrl(context, state),
    ];
    Widget frame(Widget child) => embedded ? child : MobileContent(child: child);
    return Scaffold(
      backgroundColor: embedded ? Colors.transparent : null,
      body: frame(SafeArea(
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
                leading: embedded ? null : RoundIconButton(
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
        hoverColor: isDesktopPlatform ? DesktopLook.fill(tone) : AppTone.of(context).ink.withValues(alpha: 0.05),
        focusColor: AppTone.of(context).sel.withValues(alpha: 0.14),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0)
                      // 鼠标操作的平台：两行都没有底色时中间一条细线（和设置页一样）；挨着输入框的留缝
                      isDesktopPlatform && items[i] is! _InlineField && items[i - 1] is! _InlineField
                          ? Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: SizedBox(height: 1, child: ColoredBox(color: tone.track)),
                            )
                          : const SizedBox(height: Tiles.gap),
                    PressScale(
                      child: Material(
                        // 鼠标操作的平台：输入框是真正的控件，留着底色；别的行平时没有底色
                        color: !isDesktopPlatform
                            ? tone.card
                            : items[i] is! _InlineField
                            ? Colors.transparent
                            : DesktopLook.fill(tone),
                        borderRadius: isDesktopPlatform ? PointerDensity.rowRadius : tileRadius(index: i, count: items.length),
                        clipBehavior: Clip.antiAlias,
                        // 输入框那两块：聚焦时整块一圈深蓝框，圆角和这一块的底色一样
                        child: items[i] is! _InlineField && isDesktopPlatform
                            ? FocusOutline(radius: PointerDensity.rowRadius, child: items[i])
                            : items[i] is _InlineField
                            ? FieldFrame(
                                radius: isDesktopPlatform ? PointerDensity.rowRadius : tileRadius(index: i, count: items.length),
                                child: items[i],
                              )
                            : items[i],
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

  /// Windows 专用：代理模式选择（Tun / 系统代理），RadioListTile 单选对话框。
  Widget _buildProxyMode(BuildContext context, GlobalSettingsState state) {
    final current = state.proxyMode;
    return ListTile(
      trailing: Icon(CsIcons.edit, size: 18, color: AppTone.of(context).mut),
      title: Text(S.of(context).proxyMode),
      subtitle: Text(
        current == ProxyMode.systemProxy
            ? S.of(context).proxyModeSystemProxy
            : S.of(context).proxyModeTun,
      ),
      onTap: () {
        var selected = current;
        showDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setState) => AlertDialog(
              title: Text(S.of(context).proxyMode),
              // RadioGroup 统一管理单选值，RadioListTile 从祖先继承选中态与回调。
              content: RadioGroup<ProxyMode>(
                groupValue: selected,
                onChanged: (v) => setState(() => selected = v!),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioListTile<ProxyMode>(
                      title: Text(S.of(context).proxyModeTun),
                      value: ProxyMode.tun,
                    ),
                    RadioListTile<ProxyMode>(
                      title: Text(S.of(context).proxyModeSystemProxy),
                      value: ProxyMode.systemProxy,
                    ),
                    // 告知用户系统代理覆盖范围小于 Tun（CLI/UWP 应用不走）。
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Text(
                        S.of(context).systemProxyModeTip,
                        style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              actions: dialogActions([
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    context.read<GlobalSettingsCubit>().updateProxyMode(selected);
                    Navigator.pop(ctx);
                  },
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }

  /// Windows 专用：系统代理端口输入（1024–65535），数字 TextField 对话框。
  Widget _buildMixedPort(BuildContext context, GlobalSettingsState state) {
    final current = state.mixedPort;
    // 首选端口被占用时内核会回退到其他端口：上次实际生效值与首选不同时一并展示
    final effective = CsSettingsStorage().effectiveMixedPort;
    final hasActual = effective != null && effective != current;
    return ListTile(
      trailing: Icon(CsIcons.edit, size: 18, color: AppTone.of(context).mut),
      title: Text(S.of(context).systemProxyPort),
      subtitle: Text(
        hasActual ? S.of(context).systemProxyPortActual('$current', '$effective') : '$current',
      ),
      onTap: () {
        final controller = TextEditingController(text: '$current');
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(S.of(context).systemProxyPort),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
            actions: dialogActions([
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
              ),
              TextButton(
                onPressed: () {
                  final port = int.tryParse(controller.text.trim());
                  // 校验 1024–65535，非法输入时仅忽略（不关闭对话框，留给用户改）。
                  if (port != null && port >= 1024 && port <= 65535) {
                    context.read<GlobalSettingsCubit>().updateMixedPort(port);
                    Navigator.pop(ctx);
                  }
                },
                child: Text(MaterialLocalizations.of(context).okButtonLabel),
              ),
            ]),
          ),
        );
      },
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
