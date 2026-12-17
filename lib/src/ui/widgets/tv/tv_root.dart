import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 形态的根部：和手机同一套色调，连上或断开时整套界面一起换（400ms 渐变），
/// 再按设计画布的宽度整体放大（见 [TvScale]）。
class TvRoot extends StatelessWidget {
  const TvRoot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    return TvScale(
      child: AnimatedTheme(
        data: tvTheme(Theme.of(context).brightness, connected: connected),
        duration: Motion.tone,
        child: Builder(
          builder: (context) => ColoredBox(color: AppTone.of(context).page, child: child),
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
