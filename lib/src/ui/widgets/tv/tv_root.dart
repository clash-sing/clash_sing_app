import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 形态的根部：和手机同一套色调，连上或断开时整套界面一起换（400ms 渐变），
/// 再按设计画布的宽度整体放大（见 [TvScale]）。
///
/// 确认键按住时系统的连发也在这里丢掉：一次按下只做一次动作。按住期间连上了、换了页、打开了对话框，
/// 连发会落到新的状态或新的焦点上（刚连上又断开，对话框里的第一项被直接按下）。
class TvRoot extends StatefulWidget {
  const TvRoot({super.key, required this.child});

  final Widget child;

  @override
  State<TvRoot> createState() => _TvRootState();
}

class _TvRootState extends State<TvRoot> {
  /// 会触发确认的键（和 App 默认的确认键快捷键一致）
  static final Set<LogicalKeyboardKey> _activateKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  };

  /// 只丢确认键的连发；按下、松开和别的键（方向键要连发）照常派发。
  /// 要在焦点派发之前拦：对话框不在某一页的子树里，有的确认键只有 App 默认的快捷键接。
  static KeyEventResult _dropConfirmRepeats(KeyEvent event) =>
      event is KeyRepeatEvent && _activateKeys.contains(event.logicalKey) ? KeyEventResult.handled : KeyEventResult.ignored;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_dropConfirmRepeats);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_dropConfirmRepeats);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    return TvScale(
      child: AnimatedTheme(
        data: tvTheme(Theme.of(context).brightness, connected: connected),
        // 系统开了「移除动画」时直接换好
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.tone,
        child: Builder(
          builder: (context) => ColoredBox(color: AppTone.of(context).page, child: widget.child),
        ),
      ),
    );
  }
}

/// 把 TV 的整套界面按 [TvStyle.canvasWidth] 等比放大。
///
/// 同一块 1080p 的屏，系统报的像素比可能是 1、1.5 或 2，界面拿到的逻辑宽度就是 1920、1280 或 960。
/// 按逻辑尺寸排的字和间距在 1920 宽时只有 960 宽时的一半大，隔着三米看不清。
/// 这里让子树以为屏幕是 960 宽（尺寸、安全区一起换算），再整体放大到真实大小，
/// 各种像素比下看到的大小一样。比 960 窄的屏不缩小。
class TvScale extends StatelessWidget {
  const TvScale({super.key, required this.child});

  final Widget child;

  /// 逻辑宽度 [width] 下放大多少倍。
  static double scaleFor(double width) => width > TvStyle.canvasWidth ? width / TvStyle.canvasWidth : 1.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scale = scaleFor(mq.size.width);
    // 比例是 1 时也包同样的结构：不换树形，页面状态不丢
    return MediaQuery(
      data: mq.copyWith(
        size: mq.size / scale,
        devicePixelRatio: mq.devicePixelRatio * scale,
        padding: mq.padding / scale,
        viewPadding: mq.viewPadding / scale,
        viewInsets: mq.viewInsets / scale,
        systemGestureInsets: mq.systemGestureInsets / scale,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox(width: mq.size.width / scale, height: mq.size.height / scale, child: child),
      ),
    );
  }
}
