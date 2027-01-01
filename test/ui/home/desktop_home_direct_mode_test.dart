import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、已连接、直连：下面不列节点，写清楚怎样才能选，不说「暂无节点」（订阅里有节点）。
/// 换了模式也选不了节点时（默认组是自动选择、没有代理组、订阅没了），不写去哪里选，只写不经过节点。
void main() {
  setUp(SettingsStorage.mockInit);

  VpnState connectedIn(String mode) => VpnState(
    proxyState: const ProxyStarted(),
    clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: mode),
  );

  SubscriptionItemEntry noGroups() => SubscriptionItemEntry(
    singBox: SingBox.fromJson({
      'dns': <String, dynamic>{},
      'inbounds': <dynamic>[],
      'route': <String, dynamic>{},
      'outbounds': [
        {'type': 'socks', 'tag': 'node-a', 'server': '192.0.2.1', 'server_port': 1},
      ],
    }),
    syncStatus: SyncStatus.success,
  );

  const pickHint = '切换到规则或全局后，在这里选节点';
  Finder inNodes(String text) =>
      find.descendant(of: find.byKey(const ValueKey('home-nodes')), matching: find.text(text));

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
        String state() => tester.widget<Text>(find.byKey(const ValueKey('home-state'))).data!;
        expect(state(), '直连中', reason: '流量不走代理时不写「已连接」');
        expect(find.bySemanticsLabel(RegExp('^直连中')), findsOneWidget);
        expect(inNodes(pickHint), findsOneWidget);
        expect(inNodes('直连，不经过节点'), findsNothing);
        expect(find.byKey(const ValueKey('nodes-stub')), findsNothing);

        rig.vpn.push(connectedIn('Rule'));
        await tester.pumpAndSettle();
        expect(state(), '已连接');
        expect(find.text(pickHint), findsNothing);
        expect(find.byKey(const ValueKey('nodes-stub')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    for (final (name, makeRig) in [
      ('默认组是自动选择', () => DesktopHomeRig(selectable: false)),
      ('配置里没有代理组', () => DesktopHomeRig(entry: noGroups())),
      ('连着时订阅被删', () => DesktopHomeRig(profileId: 0)),
    ]) {
      testWidgets('${platform.name}：直连、$name：只写不经过节点，不写去哪里选', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(624, 668);
          addTearDown(tester.view.reset);
          final rig = makeRig();
          addTearDown(rig.dispose);
          rig.vpn.push(connectedIn('Direct'));
          await tester.pump();
          await tester.pumpWidget(rig.page());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(pickHint), findsNothing, reason: '$name：换了模式也不能在这里选节点');
          expect(inNodes('直连，不经过节点'), findsOneWidget, reason: '$name：节点那一块写不经过节点');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }
}
