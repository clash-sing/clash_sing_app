import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_tv_shell_rig.dart';

/// 节点页打开过以后在设置页换了节点排序：回到节点页时按新的顺序排；没换时进出不重建。
void main() {
  setUp(SettingsStorage.mockInit);

  final nodes = ['n3', 'n1', 'n2'];
  final groups = [
    tvGroup('group-a', ['a0']),
    tvGroup('group-b', nodes, selected: 'n1', delays: {'n3': 20, 'n1': 30, 'n2': 10}),
  ];

  /// 屏幕上从左到右的节点
  List<String> shownOrder(TvProxiesRig rig) =>
      [...nodes]..sort((a, b) => rig.rectOf('tv-proxy-card-$a').left.compareTo(rig.rectOf('tv-proxy-card-$b').left));

  testWidgets('换了排序再回来：按新的顺序排，焦点仍在原来的节点上', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups, live: 'group-b');
    expect(shownOrder(rig), ['n3', 'n1', 'n2']);
    for (final (mode, order) in [
      (ProxiesSortMode.name, ['n1', 'n2', 'n3']),
      (ProxiesSortMode.delay, ['n2', 'n3', 'n1']),
      (ProxiesSortMode.def, ['n3', 'n1', 'n2']),
    ]) {
      await rig.go('/');
      SettingsStorage().proxiesSortMode = mode;
      await rig.go('/proxies');
      expect(shownOrder(rig), order, reason: '回到节点页应按新的排序方式排：$mode');
      rig.expectFocused('tv-proxy-card-n1');
    }
  });

  testWidgets('换了排序、原来的节点挪到还没建出来的地方：焦点跟着它，滚进屏幕', (tester) async {
    final many = [
      tvGroup('group-a', ['a0']),
      tvGroup('group-b', ['z', for (var i = 100; i < 200; i++) 'n$i']),
    ];
    final rig = await TvProxiesRig.pump(tester, groups: many, live: 'group-b');
    rig.expectFocused('tv-proxy-card-z');
    await rig.go('/');
    SettingsStorage().proxiesSortMode = ProxiesSortMode.name;
    await rig.go('/proxies');
    rig.expectFocused('tv-proxy-card-z');
    expect(find.byKey(const ValueKey('tv-proxy-card-n199')), findsOneWidget, reason: '回到节点页应按新的排序方式排');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('排序没变：进出节点页不重建', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups, live: 'group-b');
    await rig.press(LogicalKeyboardKey.arrowRight);
    final before = tester.widget(find.byType(GridView));
    for (var i = 0; i < 2; i++) {
      await rig.go('/');
      await rig.go('/proxies');
      expect(identical(tester.widget(find.byType(GridView)), before), isTrue, reason: '第 $i 次回来时整页重建了');
    }
  });

  testWidgets('逐个测速进行中进出节点页：保持原来的顺序', (tester) async {
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
    final rig = await TvProxiesRig.pump(tester, groups: groups, live: 'group-b');
    expect(shownOrder(rig), ['n2', 'n3', 'n1']);
    latencyVerdicts.beginRound();
    await rig.go('/');
    await rig.pushGroups([
      groups.first,
      tvGroup('group-b', nodes, selected: 'n1', delays: {'n3': 20, 'n1': 5, 'n2': 10}),
    ]);
    await rig.go('/proxies');
    expect(shownOrder(rig), ['n2', 'n3', 'n1']);
    latencyVerdicts.endRound();
    await tester.pump(const Duration(seconds: 2));
    await rig.settle();
    expect(shownOrder(rig), ['n1', 'n2', 'n3']);
  });

  testWidgets('节点页拆掉以后再切换、换排序：不报错', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups, live: 'group-b');
    await rig.go('/');
    await tester.pumpWidget(const SizedBox());
    SettingsStorage().proxiesSortMode = ProxiesSortMode.name;
    await rig.settle();
    expect(tester.takeException(), isNull);
  });
}
