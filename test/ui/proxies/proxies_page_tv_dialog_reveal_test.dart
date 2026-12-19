import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import 'proxies_page_tv_shell_rig.dart';

/// 拿着焦点的那一项被滚出屏幕以后，上面盖了一个对话框又关掉：焦点回到它，它也完整露出来。
/// 本来就看得见、或者没有在交还焦点时，左边的组列表不滚。
void main() {
  setUp(SettingsStorage.mockInit);

  const up = LogicalKeyboardKey.arrowUp;
  const left = LogicalKeyboardKey.arrowLeft;

  List<ClientGroup> groups() => [
    for (var i = 0; i < 30; i++) tvGroup('group-$i', ['n$i-0', 'n$i-1']),
  ];

  ScrollPosition groupList(TvProxiesRig rig) => Scrollable.of(rig.nodeOf('tv-group-item-0').context!).position;

  /// 打开时显示第 [index] 组，焦点在这一组上
  Future<TvProxiesRig> onGroup(WidgetTester tester, int index) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-$index');
    await rig.press(left);
    rig.expectFocused('tv-group-item-$index');
    return rig;
  }

  for (final (name, root) in const [('整个壳上面', true), ('这一页自己的导航里', false)]) {
    Future<void> open(TvProxiesRig rig) async {
      rig.showTvDialog(root: root);
      await rig.settle();
      expect(rig.focusedKey, 'dialog');
    }

    testWidgets('对话框弹在$name：焦点在组上、列表滚开了，关掉以后这一组完整露出来', (tester) async {
      final rig = await onGroup(tester, 27);
      groupList(rig).jumpTo(0);
      await rig.settle();
      await open(rig);
      expect(groupList(rig).pixels, 0, reason: '被对话框盖着时列表不滚');
      await rig.closeDialog(root: root);
      rig.expectFocused('tv-group-item-27', reason: '焦点应回到原来的组');
      expectNotClipped(tester, find.byKey(const ValueKey('tv-group-item-27')));
      expect(rig.shownGroup, 'group-27');
    });

    testWidgets('对话框弹在$name：这一组在列表上面看不见的地方，关掉以后也完整露出来', (tester) async {
      final rig = await onGroup(tester, 2);
      groupList(rig).jumpTo(900);
      await rig.settle();
      await open(rig);
      await rig.closeDialog(root: root);
      rig.expectFocused('tv-group-item-2', reason: '焦点应回到原来的组');
      expectNotClipped(tester, find.byKey(const ValueKey('tv-group-item-2')));
      expect(rig.shownGroup, 'group-2');
    });

    testWidgets('对话框弹在$name：这一组看得见，关掉以后列表位置不变', (tester) async {
      final rig = await onGroup(tester, 6);
      groupList(rig).jumpTo(130);
      await rig.settle();
      await open(rig);
      await rig.closeDialog(root: root);
      rig.expectFocused('tv-group-item-6');
      expect(groupList(rig).pixels, 130);
    });

    testWidgets('对话框弹在$name：盖着时断开，列表不滚、不抢焦点', (tester) async {
      final rig = await onGroup(tester, 27);
      groupList(rig).jumpTo(0);
      await rig.settle();
      await open(rig);
      await rig.disconnect();
      expect(rig.focusedKey, 'dialog');
      expect(groupList(rig).pixels, 0);
      await rig.closeDialog(root: root);
      rig.expectFocused('tv-group-item-27');
      expect(rig.shownGroup, 'group-27');
    });

    testWidgets('对话框弹在$name：焦点在测速上，关掉以后回到测速，列表不滚', (tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-27');
      await rig.press(up);
      expect(rig.focusedKey, 'tv-proxies-test');
      final before = groupList(rig).pixels;
      await open(rig);
      await rig.closeDialog(root: root);
      expect(rig.focusedKey, 'tv-proxies-test');
      expect(groupList(rig).pixels, before);
      expect(rig.shownGroup, 'group-27');
    });

    testWidgets('对话框弹在$name：焦点在节点上、网格滚开了，关掉以后这个节点完整露出来', (tester) async {
      final rig = await TvProxiesRig.pump(
        tester,
        groups: [tvGroup('group-a', [for (var i = 0; i < 80; i++) 'node-$i'], selected: 'node-30')],
      );
      rig.expectFocused('tv-proxy-card-node-30');
      final grid = Scrollable.of(rig.nodeOf('tv-proxy-card-node-30').context!).position;
      expect(grid.pixels, greaterThan(0));
      grid.jumpTo(0);
      await rig.settle();
      await open(rig);
      await rig.closeDialog(root: root);
      rig.expectFocused('tv-proxy-card-node-30', reason: '焦点应回到原来的节点');
    });
  }

  testWidgets('没有盖过对话框：焦点在组上、列表滚开了，平常的重建不把它滚回来', (tester) async {
    final rig = await onGroup(tester, 27);
    groupList(rig).jumpTo(0);
    await rig.settle();
    await rig.pushGroups(groups());
    await rig.disconnect();
    expect(rig.focusedKey, 'tv-group-item-27');
    expect(groupList(rig).pixels, 0);
  });
}
