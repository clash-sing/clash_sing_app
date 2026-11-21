import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_rig.dart';

/// 节点页里搜过以后，别处请求打开某个代理组（「查看组内节点」）：打开以后看得到这个组的成员，
/// 不被上一次的搜索词筛掉。
void main() {
  setUp(SettingsStorage.mockInit);

  final field = find.descendant(of: find.byKey(const ValueKey('proxies-search')), matching: find.byType(TextField));

  List<String> shown(WidgetTester tester) => [for (final t in tester.widgetList<ProxyTile>(find.byType(ProxyTile))) t.name];

  testWidgets('搜过以后请求打开另一个代理组：这个组的成员都在，搜索框清空', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester);
    await tester.enterText(field, 'node-b');
    await tester.pump();
    expect(shown(tester), ['node-b']);
    proxiesFocusGroup.value = 'second';
    await tester.pumpAndSettle();
    expect(proxiesFocusGroup.value, isNull);
    expect(shown(tester), ['other-a', 'other-b'], reason: '打开指定的代理组以后应看得到它的成员，不沿用上一次的搜索词');
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('请求打开的就是现在这一组：搜索词也清掉', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester);
    await tester.enterText(field, 'node-b');
    await tester.pump();
    proxiesFocusGroup.value = 'proxy';
    await tester.pumpAndSettle();
    expect(shown(tester), ['node-a', 'node-b', 'node-c']);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('请求打开的组不存在：留在原来的组，搜索词不动', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester);
    await tester.enterText(field, 'node-b');
    await tester.pump();
    proxiesFocusGroup.value = 'missing';
    await tester.pumpAndSettle();
    expect(shown(tester), ['node-b']);
    expect(tester.widget<TextField>(field).controller!.text, 'node-b');
  });

  testWidgets('自己点标签换组：搜索词留着', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester);
    await tester.enterText(field, 'other-b');
    await tester.pump();
    expect(shown(tester), isEmpty);
    await tester.tap(find.text('second'));
    await tester.pumpAndSettle();
    expect(shown(tester), ['other-b']);
    expect(tester.widget<TextField>(field).controller!.text, 'other-b');
  });
}
