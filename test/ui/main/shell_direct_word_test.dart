import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/desktop_home_rig.dart';
import 'shell_rig.dart';

/// 直连模式下流量不走代理：鼠标操作的平台的侧栏写「直连中」，不写「已连接」。平板照旧。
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
    (TargetPlatform.android, '已连接'),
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
}
