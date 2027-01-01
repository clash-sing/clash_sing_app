import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 正在看的代理组：窗口变宽变窄、订阅更新、这一页被别的页盖住以后，看的还是它。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  const all = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android});
  late ProxiesScrollRig rig;

  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().proxiesViewMode = 1;
    proxiesFocusGroup.value = null;
    rig = ProxiesScrollRig();
  });

  /// 每一组的节点名都带着组名，看得出列出来的是哪一组。
  Map<String, List<(String, int)>> groupsOf(List<String> tags, [int count = 200]) => {
    for (final tag in tags) tag: [for (var i = 0; i < count; i++) ('$tag-$i', 0)],
  };

  testWidgets('拖窗口跨过左右分栏的宽度：选中的代理组仍看得见', (tester) async {
    await rig.open(tester, groupsOf([for (var i = 0; i < 20; i++) '示例代理组$i'], 30));
    final tabs = find.byKey(const ValueKey('proxies-group-tabs'));
    final rail = find.byKey(const ValueKey('proxies-group-rail'));
    Finder label(Finder inside) => find.descendant(of: inside, matching: find.text('示例代理组17'));
    await tester.scrollUntilVisible(
      label(tabs),
      200,
      scrollable: find.descendant(of: tabs, matching: find.byType(Scrollable)),
    );
    await tester.tap(label(tabs));
    await tester.pumpAndSettle();
    for (final (width, shown) in [(1100.0, rail), (900.0, tabs), (1100.0, rail)]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpAndSettle();
      final area = tester.getRect(shown), item = tester.getRect(label(shown));
      expect(area.contains(item.topLeft) && area.contains(item.bottomRight), isTrue, reason: '宽 $width：$item 不在 $area 里');
    }
  }, variant: windows);

  testWidgets('在前面插进、去掉、换掉一个代理组：正在看的组和位置都不变', (tester) async {
    await rig.open(tester, groupsOf(['甲', '乙', '丙']));
    await tester.tap(find.text('乙'));
    await tester.pumpAndSettle();
    nodePosition(tester).jumpTo(2000);
    await tester.pump();
    final top = topNodes(tester);
    expect(top.single, startsWith('乙-'));
    for (final tags in [
      ['新', '甲', '乙', '丙'],
      ['乙', '丙'],
      ['丙', '乙'],
      ['乙', '丙', '丁'],
    ]) {
      rig.show(groupsOf(tags));
      expect(await framesOfTop(tester), everyElement(top), reason: '$tags');
      expect(tester.takeException(), isNull);
    }
    // 正在看的组没有了：看同一个位置上的那一组
    rig.show(groupsOf(['丙', '丁']));
    await tester.pumpAndSettle();
    expect(topNodes(tester).single, startsWith('丙-'));
  }, variant: all);

  testWidgets('被别的页盖着时，测速结果回来不重建；回到这一页的第一帧就是新的', (tester) async {
    await rig.open(tester, {'proxy': nodes(300), 'second': nodes(3)});
    rig.front.value = false;
    await tester.pump();
    rig.takeBuilt();
    for (var i = 1; i <= 5; i++) {
      rig.show({'proxy': nodes(300, (_) => 100 + i), 'second': nodes(3)});
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(rig.takeBuilt(), 0);
    rig.front.value = true;
    await tester.pump();
    final delays = tester.widgetList<ProxyTile>(find.byType(ProxyTile)).map((tile) => tile.delay);
    expect(delays, isNotEmpty);
    expect(delays, everyElement(105));
    // 回来以后照常跟着变
    rig.show({'proxy': nodes(300, (_) => 200), 'second': nodes(3)});
    await tester.pump();
    expect(tester.widget<ProxyTile>(find.byType(ProxyTile).first).delay, 200);
  }, variant: all);

  testWidgets('被盖着时代理组变了，这时从别的页指名打开一个新的组：打开的就是它', (tester) async {
    await rig.open(tester, groupsOf(['甲', '乙']));
    rig.front.value = false;
    await tester.pump();
    rig.show(groupsOf(['甲', '丙', '丁', '戊']));
    await tester.pump();
    proxiesFocusGroup.value = '戊';
    await tester.pump();
    rig.front.value = true;
    await tester.pumpAndSettle();
    expect(topNodes(tester), ['戊-0']);
    expect(tester.takeException(), isNull);
  }, variant: all);
}
