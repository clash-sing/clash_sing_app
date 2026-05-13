import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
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
            _buildItem(item: _buildUserAgent(context, state), context: context),
            _buildItem(
              item: ListTile(leading: Icon(Icons.link), title: Text(S.of(context).testUrl)),
              context: context,
            ),
            _buildItem(
              item: ListTile(leading: Icon(Icons.lan), title: Text(S.of(context).allowLan)),
              context: context,
            ),
            _buildItem(
              item: ListTile(leading: Icon(Icons.memory), title: Text(S.of(context).lowMemoryMode)),
              context: context,
              hasDivider: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserAgent(BuildContext context, AsyncValue<GlobalSettingsState> state) {
    return ListTile(
      leading: Icon(Icons.tag),
      title: Text(S.of(context).userAgent),
      subtitle: Text(
        SettingsStorage().userAgent ?? state.value?.userAgent ?? '',
        style: TextStyle(color: Theme.of(context).disabledColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      // trailing: Icon(Icons.arrow_right),
      onTap: () {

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
