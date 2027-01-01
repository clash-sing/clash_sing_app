import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// [mode] 是不是直连（内核给的大小写不固定）：流量不走代理。
bool isDirectMode(String? mode) => mode?.toLowerCase() == ClashMode.direct.toLowerCase();

/// 出站模式的名字（规则 / 直连 / 全局 / 阻断）。
String clashModeLabel(S l10n, String mode) {
  final lower = mode.toLowerCase();
  if (lower == ClashMode.rule.toLowerCase()) return l10n.rule;
  if (lower == ClashMode.global.toLowerCase()) return l10n.global;
  if (lower == ClashMode.direct.toLowerCase()) return l10n.direct;
  if (lower == ClashMode.block.toLowerCase()) return l10n.block;
  return mode;
}

/// 出站模式：主页那一组拼块的最下面一行，每个模式一块，选中的那块深蓝滑过去。
///
/// 断开的那一刻内核会把模式清空。主页这时正在把这一组收起来，所以这里保留最后一次的样子
/// （不可点），让收起动画有东西可收；收完以后主页会把整组拿掉。
class ClashModeSwitch extends StatefulWidget {
  const ClashModeSwitch({super.key, this.itemHeight, this.style});

  /// 一格多高。不给就是主页拼块里的那一档；放在主页那一排格子里（电脑上）时给矮的。
  final double? itemHeight;

  /// 字的样式（盖在格子的那一档上面）。
  final TextStyle? style;

  @override
  State<ClashModeSwitch> createState() => _ClashModeSwitchState();
}

class _ClashModeSwitchState extends State<ClashModeSwitch> {
  ClientClashMode? _last;

  @override
  Widget build(BuildContext context) {
    final live = context.select<VpnBloc, ClientClashMode?>(
      (bloc) => bloc.state.clashMode,
    );
    final started = context.select<VpnBloc, bool>(
      (bloc) => bloc.state.proxyState is ProxyStarted,
    );
    // 断开过程中内核会先把模式改掉、再清空：一离开已连接就不再跟着变
    final frozen = !started || live == null || live.modes.isEmpty;
    if (!frozen) _last = live;
    final clientClashMode = frozen ? _last : live;
    if (clientClashMode == null || clientClashMode.modes.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = S.of(context);
    final modes = clientClashMode.modes;
    // 内核给的当前模式和列表里的写法可能大小写不同（如 Rule / rule）
    final selected = modes.indexWhere(
      (m) => m.toLowerCase() == clientClashMode.currentMode.toLowerCase(),
    );
    return SlideGrid(
      key: const ValueKey('mode-tiles'),
      count: modes.length,
      columns: modes.length,
      selected: selected,
      itemHeight: widget.itemHeight ?? pointerExtent(50),
      joinTop: true,
      // 读屏：带上「出站模式」，否则只听到「规则，已选中」
      labelOf: (i) => l10n.a11yOutboundMode(clashModeLabel(l10n, modes[i])),
      onSelect: (i) {
        if (frozen || i == selected) return;
        context.read<VpnBloc>().add(VpnClashModeChanged(modes[i]));
      },
      itemBuilder: (context, i, _) => FitLabel(clashModeLabel(l10n, modes[i]), style: widget.style),
    );
  }
}
