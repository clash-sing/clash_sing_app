import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/global_settings/vm/global_settings_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
