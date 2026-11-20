import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

ClientStatus _status({required int down, required int up}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: up,
  downlink: down,
  uplinkTotal: 0,
  downlinkTotal: 0,
);

/// 主页格子里的网速：格子窄的时候两个数各占一行，不被截断。
void main() {
  // 测试字体每个字都是方块，比真字体宽得多：这里的 200 相当于真机上更窄的格子
  testWidgets('格子窄：下行、上行两个数各占一行，都写得全；上一次连接留下的读数不显示', (tester) async {
    final vpn = _FakeVpnBloc();
    addTearDown(vpn.close);
    LiveTraffic.fresh.value = false;
    addTearDown(() => LiveTraffic.fresh.value = false);
    // 「等这一次连接自己的状态」只在鼠标操作的平台做
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    vpn.push(VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: 964506, up: 241664)));
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: 200, child: SpeedHistory()))),
        ),
      ),
    );
    await tester.pump();
    // 刚建好时手上那一条状态可能是上一次连接留下的：不显示
    expect(find.textContaining('941.9', findRichText: true), findsNothing);
    // 这一次连接自己的第一条状态到了才显示
    // 应用里由常驻的绑定在每次状态变化时报一次；测试里自己报
    final before = vpn.state;
    final after = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: 964506, up: 241664));
    LiveTraffic.track(before, after);
    vpn.push(after);
    await tester.pump();
    await tester.pump();
    final lines = tester.renderObjectList<RenderParagraph>(
      find.descendant(of: find.byType(SpeedHistory), matching: find.byType(RichText)),
    );
    expect(lines.length, greaterThanOrEqualTo(2));
    for (final line in lines) {
      expect(line.didExceedMaxLines, isFalse, reason: line.text.toPlainText());
    }
    expect(find.textContaining('941.9', findRichText: true), findsOneWidget);
    expect(find.textContaining('236', findRichText: true), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
