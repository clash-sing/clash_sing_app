import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、已连接、直连：下面不列节点，写清楚怎样才能选，不说「暂无节点」（订阅里有节点）。
void main() {
  setUp(SettingsStorage.mockInit);

  VpnState connectedIn(String mode) => VpnState(
    proxyState: const ProxyStarted(),
    clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: mode),
  );

  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS]) {
    testWidgets('${platform.name}：换成直连时写去哪里选节点，换回规则时列出节点', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(624, 668);
        addTearDown(tester.view.reset);
        final rig = DesktopHomeRig();
        addTearDown(rig.dispose);
        rig.vpn.push(connectedIn('Direct'));
        await tester.pump();
        await tester.pumpWidget(rig.page());
        await tester.pumpAndSettle();
        expect(find.text('切换到规则或全局后，在这里选节点'), findsOneWidget);
        expect(find.byKey(const ValueKey('nodes-stub')), findsNothing);

        rig.vpn.push(connectedIn('Rule'));
        await tester.pumpAndSettle();
        expect(find.text('切换到规则或全局后，在这里选节点'), findsNothing);
        expect(find.byKey(const ValueKey('nodes-stub')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
