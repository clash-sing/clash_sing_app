import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_tv_shell_rig.dart';

/// 离开节点页以后节点在后台重排（按延迟排序，测速结果这时才回来）：回来时焦点仍在原来的节点上，
/// 并且滚进屏幕；那个节点没有了，焦点在正在显示的组上，显示的组不换。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
  });

  const count = 100;
  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  /// 第二组有 100 个节点，延迟按编号从小到大；[moved] 里的节点换成给出的延迟
  List<ClientGroup> groups({
    Map<String, int> moved = const {},
    Set<String> removed = const {},
    String selected = 'n0',
  }) {
    final nodes = [
      for (var i = 0; i < count; i++)
        if (!removed.contains('n$i')) 'n$i',
    ];
    return [
      tvGroup('group-a', ['a0', 'a1']),
      tvGroup(
        'group-b',
        nodes,
        selected: selected,
        delays: {for (var i = 0; i < count; i++) 'n$i': 10 + i * 10, ...moved},
      ),
      tvGroup('group-c', ['c0']),
    ];
  }

  Future<TvProxiesRig> onNode1(WidgetTester tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-b');
    await rig.press(right);
    rig.expectFocused('tv-proxy-card-n1');
    return rig;
  }

  bool mounted(String key) => find.byKey(ValueKey(key), skipOffstage: false).evaluate().isNotEmpty;

  testWidgets('后台重排、那一格还挂着但在屏幕外：回来时焦点仍在它上面，滚进屏幕', (tester) async {
    final rig = await onNode1(tester);
    await rig.go('/');
    // 一屏之外、仍在预建范围里的一行
    final viewport = tester.getRect(find.byType(GridView, skipOffstage: false));
    var row = 0;
    for (var i = 0; i < count; i += 4) {
      final finder = find.byKey(ValueKey('tv-proxy-card-n$i'), skipOffstage: false);
      if (finder.evaluate().isEmpty) break;
      if (tester.getRect(finder).top > viewport.bottom) row = i ~/ 4;
    }
    expect(row, greaterThan(0), reason: '前提：有一行挂着但在屏幕外');
    await rig.pushGroups(groups(moved: {'n1': 10 + row * 40 + 15}));
    expect(mounted('tv-proxy-card-n1'), isTrue, reason: '前提：还挂着');
    expect(rig.focusedKey, 'home', reason: '后台重排不抢主屏的焦点');

    await rig.go('/proxies');
    rig.expectFocused('tv-proxy-card-n1');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('后台重排、那一格已经拆掉：回来时焦点仍在它上面，滚进屏幕，显示的组不换', (tester) async {
    final rig = await onNode1(tester);
    await rig.go('/');
    // 正在用的节点也排到后面、没建出来：没有默认焦点可退
    await rig.pushGroups(groups(moved: {'n0': 9998, 'n1': 5000}));
    expect(mounted('tv-proxy-card-n1'), isFalse, reason: '前提：已经拆掉');
    expect(mounted('tv-proxy-card-n0'), isFalse, reason: '前提：正在用的节点也没建出来');
    expect(rig.focusedKey, 'home');

    rig.router.go('/proxies');
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig.shownGroup, 'group-b', reason: '回来时显示的组不该换');
    }
    await rig.settle();
    rig.expectFocused('tv-proxy-card-n1');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('后台时那个节点被删掉：回来时焦点在正在显示的组上，不是第一组', (tester) async {
    final rig = await onNode1(tester);
    await rig.go('/');
    await rig.pushGroups(groups(removed: {'n1'}, moved: {'n0': 9998}));
    await rig.go('/proxies');
    expect(rig.shownGroup, 'group-b', reason: '回来时显示的组不该换');
    rig.expectFocused('tv-group-item-1');
  });

  testWidgets('后台重排后发现原节点和正在用的都没建出来、离开前在测速上或组上：仍回到那里', (tester) async {
    final rig = await onNode1(tester);
    await rig.press(up);
    await rig.go('/');
    await rig.pushGroups(groups(moved: {'n0': 9998, 'n1': 5000}));
    await rig.go('/proxies');
    expect(rig.focusedKey, 'tv-proxies-test');
    expect(rig.shownGroup, 'group-b');

    await rig.press(left);
    rig.expectFocused('tv-group-item-1');
    await rig.go('/');
    await rig.pushGroups(groups());
    await rig.go('/proxies');
    rig.expectFocused('tv-group-item-1');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('没有重排：回来时滚动位置和焦点都不变', (tester) async {
    final rig = await onNode1(tester);
    await rig.press(down, 12);
    final key = rig.focusedKey;
    final position = Scrollable.of(rig.nodeOf(key).context!).position;
    final before = position.pixels;
    expect(before, greaterThan(0));
    await rig.go('/');
    await rig.go('/proxies');
    rig.expectFocused(key);
    expect(position.pixels, before);
  });

  testWidgets('后台换了订阅、正在用的节点在下面：照旧忘掉上次的位置，焦点在正在用的节点上', (tester) async {
    final rig = await onNode1(tester);
    await rig.go('/');
    rig.proxies.push(groups(selected: 'n90'));
    // ignore: invalid_use_of_visible_for_testing_member
    rig.profile.emit(rig.profile.state.copyWith(profileId: 2));
    await rig.settle();
    expect(rig.focusedKey, 'home');
    await rig.go('/proxies');
    rig.expectFocused('tv-proxy-card-n90');
  });

  testWidgets('对话框盖着时重排：关掉以后焦点仍在原来的节点上，滚进屏幕', (tester) async {
    final rig = await onNode1(tester);
    await rig.openDialog();
    await rig.pushGroups(groups(moved: {'n0': 9998, 'n1': 5000}));
    expect(rig.focusedKey, 'dialog');
    await rig.closeDialog();
    rig.expectFocused('tv-proxy-card-n1');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('在前台重排、那一格被拆掉：焦点跟着它，显示的组一帧也不换', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), live: 'group-a');
    await rig.press(left);
    await rig.press(down);
    await rig.press(right, 2);
    rig.expectFocused('tv-proxy-card-n1');
    rig.proxies.push(groups(moved: {'n0': 9998, 'n1': 5000}));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig.shownGroup, 'group-b');
    }
    await rig.settle();
    rig.expectFocused('tv-proxy-card-n1');
  });

  for (final key in [up, down, left, right]) {
    testWidgets('重排后等那一格建出来的一帧里按${key.keyLabel}：焦点仍跟着节点，显示的组不换', (tester) async {
      final rig = await onNode1(tester);
      rig.proxies.push(groups(moved: {'n0': 9998, 'n1': 5000}));
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig.focusedKey, 'tv-group-item-1', reason: '这一帧焦点应先放在正在显示的组上');
      await tester.sendKeyEvent(key);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(rig.shownGroup, 'group-b');
      }
      await rig.settle();
      rig.expectFocused('tv-proxy-card-n1');
      // 之后方向键照常按新的位置走
      await rig.press(left);
      expect(rig.focusedKey, isNot('tv-proxy-card-n1'));
      expect(rig.shownGroup, 'group-b');
    });
  }
}
