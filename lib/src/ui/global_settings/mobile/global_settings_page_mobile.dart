import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class GlobalSettingsPageMobile extends StatelessWidget {
  const GlobalSettingsPageMobile({super.key});
  @override
  Widget build(BuildContext context) {
    final state = context.watch<GlobalSettingsCubit>().state;
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).globalSettings)),
      body: SingleChildScrollView(
        child: Column(
          children: [
            if (io.Platform.isWindows) ...[
              _buildItem(item: _buildProxyMode(context, state), context: context),
              _buildItem(item: _buildMixedPort(context, state), context: context),
            ],
            _buildItem(item: _buildUserAgent(context, state), context: context),
            _buildItem(item: _buildTestUrl(context, state), context: context),
          ],
        ),
      ),
    );
  }

  Widget _buildUserAgent(BuildContext context, GlobalSettingsState state) {
    return ListTile(
      leading: Icon(Icons.tag),
      // 「默认」语义：本项是各订阅个性化 UA 的全局回退默认值
      title: Text(S.of(context).globalSettingsDefaultUserAgent),
      subtitle: Text(
        state.userAgent.isNotEmpty ? state.userAgent : state.defaultUserAgent,
        style: TextStyle(color: Theme.of(context).disabledColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        final controller = TextEditingController(text: state.userAgent);
        showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: Text(S.of(context).globalSettingsDefaultUserAgent),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: state.defaultUserAgent,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    context.read<GlobalSettingsCubit>().updateUserAgent(controller.text);
                    Navigator.pop(context);
                  },
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildTestUrl(BuildContext context, GlobalSettingsState state) {
    return ListTile(
      leading: Icon(Icons.link),
      // 「默认」语义：本项是各订阅个性化测速 URL 的全局回退默认值
      title: Text(S.of(context).globalSettingsDefaultTestUrl),
      subtitle: Text(
        state.testUrl.isNotEmpty ? state.testUrl : state.defaultTestUrl,
        style: TextStyle(color: Theme.of(context).disabledColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        final controller = TextEditingController(text: state.testUrl);
        showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: Text(S.of(context).globalSettingsDefaultTestUrl),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: state.defaultTestUrl,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    context.read<GlobalSettingsCubit>().updateTestUrl(controller.text);
                    Navigator.pop(context);
                  },
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Windows 专用：代理模式选择（Tun / 系统代理），RadioListTile 单选对话框。
  Widget _buildProxyMode(BuildContext context, GlobalSettingsState state) {
    final current = state.proxyMode;
    return ListTile(
      leading: Icon(Icons.swap_horiz),
      title: Text(S.of(context).proxyMode),
      subtitle: Text(
        current == ProxyMode.systemProxy
            ? S.of(context).proxyModeSystemProxy
            : S.of(context).proxyModeTun,
        style: TextStyle(color: Theme.of(context).disabledColor),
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
              actions: [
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
              ],
            ),
          ),
        );
      },
    );
  }

  /// Windows 专用：系统代理端口输入（1024–65535），数字 TextField 对话框。
  Widget _buildMixedPort(BuildContext context, GlobalSettingsState state) {
    final current = state.mixedPort;
    return ListTile(
      leading: Icon(Icons.router),
      title: Text(S.of(context).systemProxyPort),
      subtitle: Text(
        '$current',
        style: TextStyle(color: Theme.of(context).disabledColor),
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
            actions: [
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
            ],
          ),
        );
      },
    );
  }

  Widget _buildItem({required Widget item, required BuildContext context, bool hasDivider = true}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        item,
        if (hasDivider) Divider(height: 1, color: Theme.of(context).dividerColor),
      ],
    );
  }
}
