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
      return _buildSegments(context, clientClashMode);
    }
  }

  Widget _buildSegments(
    BuildContext context,
    ClientClashMode clientClashMode,
  ) {
    Widget getIcon(String mode) {
      if (mode == ClashMode.rule) {
        return Icon(Icons.rule);
      } else if (mode == ClashMode.global) {
        return Icon(Icons.public);
      } else if (mode == ClashMode.direct) {
        return Icon(Icons.call_made);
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

    // Material 3 分段按钮：选中态由组件给出（填充色 + 读屏的选中状态），
    // 不再自己画描边方块
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          for (final mode in clientClashMode.modes)
            ButtonSegment<String>(
              value: mode,
              icon: getIcon(mode),
              label: getLabel(mode),
            ),
        ],
        selected: {clientClashMode.currentMode},
        onSelectionChanged: (selection) {
          final mode = selection.first;
          if (mode == clientClashMode.currentMode) return;
          context.read<VpnBloc>().add(VpnClashModeChanged(mode));
        },
      ),
    );
  }
}
