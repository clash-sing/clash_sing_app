import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import 'proxies_page_tv_shell_rig.dart';

/// 左边的组很多、一屏放不下时：组拿到焦点就完整露出来（连同放大的那一点），已经看得见时列表不滚。
void main() {
  setUp(SettingsStorage.mockInit);

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;

  List<ClientGroup> groups({bool selectable = true}) => [
    for (var i = 0; i < 30; i++) tvGroup('group-$i', ['n$i-0', 'n$i-1'], selectable: selectable),
  ];

  void expectRevealed(WidgetTester tester, TvProxiesRig rig, String key) {
    rig.expectFocused(key, reason: '焦点应在正在显示的组上');
    expectNotClipped(tester, find.byKey(ValueKey(key)));
  }

  for (final index in [27, 29]) {
    testWidgets('第 $index 组：从最左一列的节点按 ←，这一组滚进屏幕', (tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-$index');
      await rig.press(left);
      expectRevealed(tester, rig, 'tv-group-item-$index');
      expect(rig.shownGroup, 'group-$index');
    });

    testWidgets('第 $index 组：从测速按 ←，这一组滚进屏幕', (tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-$index');
      await rig.press(up);
      expect(rig.focusedKey, 'tv-proxies-test');
      await rig.press(left);
      expectRevealed(tester, rig, 'tv-group-item-$index');
    });

    testWidgets('第 $index 组自动选节点：打开时默认焦点在这一组上，滚进屏幕', (tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(selectable: false), live: 'group-$index');
      expectRevealed(tester, rig, 'tv-group-item-$index');
    });

    testWidgets('第 $index 组：焦点在测速上时断开，焦点交给这一组并滚进屏幕', (tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-$index');
      await rig.press(up);
      expect(rig.focusedKey, 'tv-proxies-test');
      await rig.disconnect();
      expectRevealed(tester, rig, 'tv-group-item-$index');
    });
  }

  testWidgets('离开时焦点在组上、后台时列表滚开了：回来时这一组滚进屏幕', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-28');
    await rig.press(left);
    await rig.go('/');
    Scrollable.of(rig.nodeOf('tv-group-item-28').context!).position.jumpTo(0);
    await rig.settle();
    await rig.go('/proxies');
    expectRevealed(tester, rig, 'tv-group-item-28');
  });

  testWidgets('这一组在列表上面看不见的地方：也滚进屏幕', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-2');
    Scrollable.of(rig.nodeOf('tv-group-item-2').context!).position.jumpTo(900);
    await rig.settle();
    await rig.press(left);
    expectRevealed(tester, rig, 'tv-group-item-2');
  });

  testWidgets('已经完整看得见：列表不滚；组之间按 ↑↓ 走到哪里，哪里就看得见', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-6');
    final position = Scrollable.of(rig.nodeOf('tv-group-item-6').context!).position;
    position.jumpTo(130);
    await rig.settle();
    await rig.press(left);
    rig.expectFocused('tv-group-item-6');
    expect(position.pixels, 130);

    for (var i = 7; i < 30; i++) {
      await rig.press(down);
      rig.expectFocused('tv-group-item-$i');
    }
    for (var i = 28; i >= 0; i--) {
      await rig.press(up);
      rig.expectFocused('tv-group-item-$i');
    }
  });

  testWidgets('按 ↓ 走到最后一组：左列滚到底，下面留出安全区', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-25');
    await rig.press(left);
    await rig.press(down, 4);
    rig.expectFocused('tv-group-item-29');
    expectListEnd(tester, find.byKey(const ValueKey('tv-group-item-29')));
  });

  testWidgets('从下面的组一路按 ↑ 回到第一组：左列滚到顶，放大的那一点不被切掉', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-12');
    await rig.press(left);
    await rig.press(down, 4);
    await rig.press(up, 16);
    expectRevealed(tester, rig, 'tv-group-item-0');
  });

  testWidgets('打开时焦点在节点上、正在显示的组在左列首屏以外：左列滚到它，焦点不动', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-27');
    rig.expectFocused('tv-proxy-card-n27-0');
    rig.expectInView('tv-group-item-27');
  });

  testWidgets('在主屏时正在用的组变了、新的组在左列首屏以外：回来时左列滚到它，焦点在节点上', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-0');
    await rig.go('/');
    rig.group.push(chainOf(groups(), 'group-25'));
    await rig.settle();
    await rig.go('/proxies');
    expect(rig.shownGroup, 'group-25');
    rig.expectFocused('tv-proxy-card-n25-0');
    rig.expectInView('tv-group-item-25');

    // 往回换到上面的组也一样
    await rig.go('/');
    rig.group.push(chainOf(groups(), 'group-1'));
    await rig.settle();
    await rig.go('/proxies');
    rig.expectFocused('tv-proxy-card-n1-0');
    rig.expectInView('tv-group-item-1');
  });

  testWidgets('打开时分组还没到、之后才到：左列也滚到正在显示的组', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: const []);
    rig.group.push(chainOf(groups(), 'group-27'));
    await rig.pushGroups(groups());
    rig.expectFocused('tv-proxy-card-n27-0');
    rig.expectInView('tv-group-item-27');
  });

  testWidgets('显示的组没有换：重建时左列留在原来滚到的地方', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-27');
    final position = Scrollable.of(rig.nodeOf('tv-group-item-27').context!).position;
    position.jumpTo(0);
    await rig.settle();
    await rig.pushGroups(groups());
    expect(position.pixels, 0);
  });
}
