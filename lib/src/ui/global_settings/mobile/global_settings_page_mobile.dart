import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/global_settings/vm/global_settings_vm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class GlobalSettingsPageMobile extends ConsumerWidget {
  const GlobalSettingsPageMobile({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(globalSettingsVMProvider);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).globalSettings)),
      body: SingleChildScrollView(
        child: Column(
          children: [
            if (io.Platform.isWindows) ...[
              _buildItem(item: _buildProxyMode(context, ref, state), context: context),
              _buildItem(item: _buildMixedPort(context, ref, state), context: context),
            ],
            _buildItem(item: _buildUserAgent(context, ref, state), context: context),
            _buildItem(item: _buildTestUrl(context, ref, state), context: context),
          ],
        ),
      ),
    );
  }

  Widget _buildUserAgent(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<GlobalSettingsState> state,
  ) {
    return ListTile(
      leading: Icon(Icons.tag),
      title: Text(S.of(context).userAgent),
      subtitle: Text(
        state.value?.userAgent.isNotEmpty == true
            ? state.value!.userAgent
            : (state.value?.defaultUserAgent ?? ''),
        style: TextStyle(color: Theme.of(context).disabledColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        final controller = TextEditingController(text: state.value?.userAgent);
        showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: Text(S.of(context).userAgent),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: state.value?.defaultUserAgent,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(globalSettingsVMProvider.notifier).updateUserAgent(controller.text);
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

  Widget _buildTestUrl(BuildContext context, WidgetRef ref, AsyncValue<GlobalSettingsState> state) {
    return ListTile(
      leading: Icon(Icons.link),
      title: Text(S.of(context).testUrl),
      subtitle: Text(
        state.value?.testUrl.isNotEmpty == true
            ? state.value!.testUrl
            : (state.value?.defaultTestUrl ?? ''),
        style: TextStyle(color: Theme.of(context).disabledColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        final controller = TextEditingController(text: state.value?.testUrl);
        showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: Text(S.of(context).testUrl),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: state.value?.defaultTestUrl,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(globalSettingsVMProvider.notifier).updateTestUrl(controller.text);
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
  Widget _buildProxyMode(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<GlobalSettingsState> state,
  ) {
    final current = state.value?.proxyMode ?? ProxyMode.tun;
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
                    ref.read(globalSettingsVMProvider.notifier).updateProxyMode(selected);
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
  Widget _buildMixedPort(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<GlobalSettingsState> state,
  ) {
    final current = state.value?.mixedPort ?? 8890;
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
                    ref.read(globalSettingsVMProvider.notifier).updateMixedPort(port);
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
