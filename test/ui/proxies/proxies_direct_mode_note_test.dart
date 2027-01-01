import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import 'proxies_page_rig.dart';
import 'proxies_page_tv_shell_rig.dart';

/// 连着、出站模式是直连时，节点页写一句「直连，不经过节点」：列表照旧高亮选着的节点，没有这一句会以为还在用它。
void main() {
  setUp(SettingsStorage.mockInit);

  VpnState connectedIn(String mode) => VpnState(
    proxyState: const ProxyStarted(),
    clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: mode),
  );

  testWidgets('选直连时写出来，换回规则、断开以后撤掉', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester);
    final note = find.text('直连，不经过节点');
    rig.vpn.push(connectedIn('Direct'));
    await tester.pumpAndSettle();
    expect(note, findsOneWidget);
    expect(find.text('node-a'), findsOneWidget);
    rig.vpn.push(connectedIn('Rule'));
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    rig.vpn.push(connectedIn('Direct'));
    await tester.pumpAndSettle();
    rig.vpn.push(const VpnState());
    await tester.pumpAndSettle();
    expect(note, findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows}));

  testWidgets('电视：选直连时网格上面写出来，仍能换节点；换回规则撤掉', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [tvGroup('group-a', ['n0', 'n1'])]);
    final note = find.text('Direct, no proxy');
    expect(note, findsNothing);
    rig.vpn.push(connectedIn('Direct'));
    await rig.settle();
    expect(note, findsOneWidget);
    await rig.press(LogicalKeyboardKey.arrowRight);
    rig.expectFocused('tv-proxy-card-n1');
    await rig.press(LogicalKeyboardKey.select);
    expect(rig.proxies.picked, [('group-a', 'n1')]);
    rig.vpn.push(connectedIn('Rule'));
    await rig.settle();
    expect(note, findsNothing);
  });

  testWidgets('电视：自动选节点的组，选直连时两句都写', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [tvGroup('group-a', ['n0', 'n1'], selectable: false)]);
    rig.vpn.push(connectedIn('Direct'));
    await rig.settle();
    expect(find.textContaining('Direct, no proxy\n'), findsOneWidget);
  });
}
