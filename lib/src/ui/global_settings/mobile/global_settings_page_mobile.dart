import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GlobalSettingsPageMobile extends ConsumerStatefulWidget {
  const GlobalSettingsPageMobile({super.key});

  @override
  ConsumerState<GlobalSettingsPageMobile> createState() => _GlobalSettingsPageMobileState();
}

class _GlobalSettingsPageMobileState extends ConsumerState<GlobalSettingsPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).globalSettings)),
      body: Column(
        children: [
          _buildItem(
            item: ListTile(leading: Icon(Icons.info), title: Text(S.of(context).logLevel)),
            context: context,
          ),
          _buildItem(
            item: ListTile(leading: Icon(Icons.tag), title: Text(S.of(context).userAgent)),
            context: context,
          ),
          _buildItem(
            item: ListTile(leading: Icon(Icons.link), title: Text(S.of(context).testUrl)),
            context: context,
          ),
          _buildItem(
            item: ListTile(leading: Icon(Icons.lan),title: Text(S.of(context).allowLan)),
            context: context,
          ),
          _buildItem(
            item: ListTile(leading: Icon(Icons.memory),title: Text(S.of(context).lowMemoryMode)),
            context: context,
            hasDivider: false,
          ),
        ],
      ),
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
