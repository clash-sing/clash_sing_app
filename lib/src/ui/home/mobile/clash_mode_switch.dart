import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class ClashModeSwitch extends ConsumerWidget {
  const ClashModeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(clashModeStreamProvider);
    final ClientClashMode? clientClashMode = asyncValue.value;
    if (clientClashMode == null) {
      return const SizedBox.shrink();
    } else {
      return Row(
        spacing: 16.0,
        mainAxisAlignment: MainAxisAlignment.center,
        children: _buildChildren(context, clientClashMode, ref),
      );
    }
  }

  List<Widget> _buildChildren(BuildContext context, ClientClashMode clientClashMode, WidgetRef ref) {
    Widget getIcon(String mode) {
      if (mode == ClashMode.rule) {
        return Icon(Icons.rule,);
      } else if (mode == ClashMode.global) {
        return Icon(Icons.public);
      } else if (mode == ClashMode.direct) {
        return Icon(Icons.arrow_forward);
      } else if (mode == ClashMode.block) {
        return Icon(Icons.block);
      } else {
        return Icon(Icons.auto_awesome);
      }
    }
    Widget getLabel(String mode) {
      if (mode.toLowerCase() == ClashMode.rule.toLowerCase()) {
        return Text(S.of(context).clashModeRule);
      } else if (mode.toLowerCase() == ClashMode.global) {
        return Text(S.of(context).clashModeGlobal);
      } else if (mode.toLowerCase() == ClashMode.direct) {
        return Text(S.of(context).clashModeDirect);
      } else if (mode.toLowerCase() == ClashMode.block) {
        return Text(S.of(context).clashModeBlock);
      } else {
        return Text(mode);
      }
    }
    final children = clientClashMode.modes.map((mode) {
      return Expanded(
        child: InkWell(
          onTap: mode == clientClashMode.currentMode ? null : () {
            ref.read(flutterSingBoxProvider).setClashMode(mode);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            decoration: BoxDecoration(
              color: mode == clientClashMode.currentMode ? Theme.of(context).colorScheme.inversePrimary : Colors.transparent,
              border: Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                getIcon(mode),
                getLabel(mode),
              ],
            ),
          ),
        ),
      );
    }).toList();
    return children;
  }
}

