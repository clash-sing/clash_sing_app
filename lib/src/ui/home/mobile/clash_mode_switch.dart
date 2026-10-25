import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

class ClashModeSwitch extends StatelessWidget {
  const ClashModeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final clientClashMode = context.select<VpnBloc, ClientClashMode?>(
      (bloc) => bloc.state.clashMode,
    );
    if (clientClashMode == null) {
      return const SizedBox.shrink();
    } else {
      return Row(spacing: 16.0, children: _buildChildren(context, clientClashMode));
    }
  }

  List<Widget> _buildChildren(
    BuildContext context,
    ClientClashMode clientClashMode,
  ) {
    Widget getIcon(String mode) {
      if (mode == ClashMode.rule) {
        return Icon(Icons.rule);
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
        return Text(S.of(context).rule);
      } else if (mode.toLowerCase() == ClashMode.global) {
        return Text(S.of(context).global);
      } else if (mode.toLowerCase() == ClashMode.direct) {
        return Text(S.of(context).direct);
      } else if (mode.toLowerCase() == ClashMode.block) {
        return Text(S.of(context).block);
      } else {
        return Text(mode);
      }
    }

    return clientClashMode.modes.map((mode) {
      return Expanded(
        child: InkWell(
          onTap: mode == clientClashMode.currentMode
              ? null
              : () {
                  context.read<VpnBloc>().add(VpnClashModeChanged(mode));
                },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            decoration: BoxDecoration(
              color: mode == clientClashMode.currentMode
                  ? Theme.of(context).splashColor
                  : Colors.transparent,
              border: Border.all(color: Theme.of(context).dividerColor, width: 1),
              borderRadius: BorderRadius.circular(4.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [getIcon(mode), getLabel(mode)],
            ),
          ),
        ),
      );
    }).toList();
  }
}
