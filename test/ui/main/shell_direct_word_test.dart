import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import '../home/desktop_home_rig.dart';
import 'shell_rig.dart';

/// 直连模式下流量不走代理：侧栏、底部栏的电源键和阶段播报都写「直连中」，不写「已连接」。
void main() {
  setUp(SettingsStorage.mockInit);

  VpnState connectedIn(String mode) => VpnState(
    proxyState: const ProxyStarted(),
    clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: mode),
  );
  Finder inBar(String text) => find.descendant(
    of: find.descendant(of: find.byType(DesktopSidebar), matching: find.byType(StatusWord)),
    matching: find.text(text),
  );

  for (final (platform, direct) in [
    (TargetPlatform.windows, '直连中'),
    (TargetPlatform.macOS, '直连中'),
    (TargetPlatform.android, '直连中'),
  ]) {
    testWidgets('${platform.name}：连着、直连时侧栏写「$direct」，换回规则写「已连接」', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      final rig = ShellRig();
      addTearDown(rig.dispose);
      final home = DesktopHomeRig();
      addTearDown(home.dispose);
      try {
        rig.vpn.push(connectedIn('direct'));
        await rig.pump(tester, width: 1000, proxies: home.proxies);
        await tester.pump(const Duration(seconds: 1));
        expect(inBar(direct), findsWidgets);
        rig.vpn.push(connectedIn('Rule'));
        await tester.pumpAndSettle();
        expect(inBar('已连接'), findsWidgets);
        if (direct != '已连接') expect(inBar(direct), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final width in [400.0, 1000.0]) {
    testWidgets('安卓，$width 宽：直连时电源键的读屏名称是「直连中」，仍是打开的开关；换模式播报一次', (tester) async {
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
        message,
      ) async {
        if (message case {'type': 'announce', 'data': {'message': final String text}}) said.add(text);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
          SystemChannels.accessibility,
          null,
        ),
      );
      final rig = ShellRig();
      addTearDown(rig.dispose);
      final home = DesktopHomeRig();
      addTearDown(home.dispose);
      rig.vpn.push(connectedIn('Rule'));
      await rig.pump(tester, width: width, proxies: home.proxies);
      await tester.pump(const Duration(seconds: 1));
      final power = find.byKey(const ValueKey('power-button'));
      expect(tester.getSemantics(power).label, '已连接');
      rig.vpn.push(connectedIn('direct'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(power), isSemantics(label: '直连中', isToggled: true));
      expect(said, ['直连中']);
    }, variant: const TargetPlatformVariant({TargetPlatform.android}));
  }
}
