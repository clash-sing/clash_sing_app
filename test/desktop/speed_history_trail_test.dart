import 'dart:ui' as ui;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/recording_vpn_bloc.dart';

const _line = Color(0xFF0000FF);
const _trail = Color(0xFF00FF00);
const _key = ValueKey('wave');

ClientStatus _status(int down) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: 0,
  downlink: down,
  uplinkTotal: 0,
  downlinkTotal: 0,
);

/// 网速曲线的颜色：最右边的「此刻」是一个颜色，越往左越接近另一个；换了主题跟着换。
void main() {
  testWidgets('「此刻」是蓝的，旧的那一头接近尾色；只换尾色时也重画', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final vpn = RecordingVpnBloc();
    addTearDown(vpn.close);
    addTearDown(() => LiveTraffic.fresh.value = false);
    Future<void> show(Color trail) => tester.pumpWidget(
      VpnBlocProvider.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 600,
                height: 80,
                child: SpeedHistory.wave(key: _key, fill: const Color(0xFFFFFFFF), line: _line, trail: trail),
              ),
            ),
          ),
        ),
      ),
    );
    // 蓝减绿：曲线那一层在 x 附近一条竖线上，最偏蓝或最偏绿的程度
    Future<int> lean(double x) async {
      final layer = tester.renderObject<RenderRepaintBoundary>(
        find.descendant(of: find.byKey(_key), matching: find.byType(RepaintBoundary)),
      );
      late final ByteData data;
      late final int width, height;
      await tester.runAsync(() async {
        final image = await layer.toImage();
        (width, height) = (image.width, image.height);
        data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        image.dispose();
      });
      var most = 0;
      for (var y = 0; y < height; y++) {
        final at = (y * width + x.toInt()) * 4;
        final d = data.getUint8(at + 2) - data.getUint8(at + 1);
        if (d.abs() > most.abs()) most = d;
      }
      return most;
    }

    try {
      var state = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(0));
      vpn.push(state);
      await show(_trail);
      for (var i = 0; i < SpeedSamples.capacity + 5; i++) {
        final next = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(3 * 1048576));
        LiveTraffic.track(state, next);
        vpn.push(next);
        state = next;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(await lean(570), greaterThan(150), reason: '右边是蓝的');
      expect(await lean(20), lessThan(-50), reason: '左边是尾色');
      // 圆点（和它散开的光晕）右边什么都不画：线在圆点处结束，下面的渐变也是
      expect(await lean(599), 0, reason: '圆点右边没有线，也没有渐变');
      await show(_line);
      await tester.pump();
      expect(await lean(20), greaterThan(50), reason: '尾色换了，曲线跟着重画');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
