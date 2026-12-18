import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_tv_shell_rig.dart';

/// 电视节点页在前台时总有一个看得见、按得动的焦点：拿着焦点的项拿不了焦点或不在了，
/// 焦点交给正在显示的那一组；原来的焦点还在时不动它（断开以后节点不能换，但仍能看）；
/// 页面没露在外面时不抢焦点。
void main() {
  setUp(SettingsStorage.mockInit);

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  final first = tvGroup('group-a', ['a0', 'a1', 'a2']);
  ClientGroup second({List<String> nodes = const ['b0', 'b1', 'b2'], bool selectable = true}) =>
      tvGroup('group-b', nodes, selectable: selectable);
  final third = tvGroup('group-c', ['c0', 'c1']);

  /// 打开时就显示第二组，焦点从正在用的节点往右走到 b1：左边的组都还没拿过焦点
  Future<TvProxiesRig> onSecond(WidgetTester tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [first, second(), third], live: 'group-b');
    await rig.press(right);
    rig.expectFocused('tv-proxy-card-b1');
    return rig;
  }

  testWidgets('焦点在节点上时断开：留在原来的节点上，不换成别的组，方向键能继续走；连回来焦点留在原处', (tester) async {
    final rig = await onSecond(tester);
    await rig.disconnect();
    rig.expectFocused('tv-proxy-card-b1', reason: '断开以后焦点应留在原来的节点上');
    expect(rig.shownGroup, 'group-b');
    expect(rig.paintedFocused, ['tv-proxy-card-b1']);

    await rig.press(right);
    rig.expectFocused('tv-proxy-card-b2');

    await rig.connect();
    rig.expectFocused('tv-proxy-card-b2');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('断开时不经过别的组：正在显示的组一帧也不换', (tester) async {
    final rig = await onSecond(tester);
    rig.vpn.push(const VpnState(proxyState: ProxyStopped()));
    rig.group.push(const []);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig.shownGroup, 'group-b', reason: '第 $i 帧');
    }
    rig.expectFocused('tv-proxy-card-b1');
  });

  testWidgets('焦点在测速上时断开：交给正在显示的组，测速和节点都不再画成有焦点的样子', (tester) async {
    final rig = await onSecond(tester);
    await rig.press(up);
    expect(rig.focusedKey, 'tv-proxies-test');
    await rig.disconnect();
    rig.expectFocused('tv-group-item-1', reason: '断开以后焦点应在正在显示的组上');
    expect(rig.paintedFocused, ['tv-group-item-1']);
    await rig.press(down);
    rig.expectFocused('tv-group-item-2');
    await rig.press(up);
    rig.expectFocused('tv-group-item-1');
  });

  testWidgets('焦点本来就在组上时断开：不动', (tester) async {
    final rig = await onSecond(tester);
    await rig.press(left, 2);
    rig.expectFocused('tv-group-item-1');
    await rig.disconnect();
    rig.expectFocused('tv-group-item-1');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('这一组变成自动选节点的：焦点在节点上、在测速上时都不动', (tester) async {
    final rig = await onSecond(tester);
    await rig.pushGroups([first, second(selectable: false), third]);
    rig.expectFocused('tv-proxy-card-b1', reason: '不能换以后焦点应留在原来的节点上');
    expect(rig.shownGroup, 'group-b');

    await rig.pushGroups([first, second(), third]);
    await rig.press(up);
    expect(rig.focusedKey, 'tv-proxies-test');
    await rig.pushGroups([first, second(selectable: false), third]);
    expect(rig.focusedKey, 'tv-proxies-test');
  });

  testWidgets('拿着焦点的节点被删掉：焦点交给正在显示的组', (tester) async {
    final rig = await onSecond(tester);
    await rig.pushGroups([first, second(nodes: ['b0', 'b2']), third]);
    rig.expectFocused('tv-group-item-1', reason: '节点没有了以后焦点应在正在显示的组上');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('这一组的节点全没了：焦点交给正在显示的组', (tester) async {
    final rig = await onSecond(tester);
    await rig.pushGroups([first, second(nodes: const []), third]);
    rig.expectFocused('tv-group-item-1', reason: '节点没有了以后焦点应在正在显示的组上');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('正在显示的组被删掉、后面没有组了：焦点在换上来的那一组上', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [first, second(), third], live: 'group-c');
    rig.expectFocused('tv-proxy-card-c0');
    await rig.pushGroups([first, second()]);
    expect(rig.shownGroup, 'group-b');
    rig.expectFocused('tv-group-item-1', reason: '组没有了以后焦点应在正在显示的组上');
  });

  testWidgets('正在显示的组被删掉、换上来的组里有同名的节点：焦点仍交给组', (tester) async {
    final same = tvGroup('group-c', ['b0', 'b1']);
    final rig = await TvProxiesRig.pump(tester, groups: [first, second(), same], live: 'group-b');
    rig.expectFocused('tv-proxy-card-b0');
    await rig.pushGroups([first, same]);
    expect(rig.shownGroup, 'group-c');
    rig.expectFocused('tv-group-item-1', reason: '组没有了以后焦点应在正在显示的组上');
  });

  testWidgets('前面的组被删掉：仍显示原来的组，拿着焦点的节点不变；焦点在组上时跟着它挪位置', (tester) async {
    final rig = await onSecond(tester);
    await rig.pushGroups([second(), third]);
    expect(rig.shownGroup, 'group-b', reason: '正在看的组还在，不换成别的组');
    rig.expectFocused('tv-proxy-card-b1');

    await rig.pushGroups([first, second(), third]);
    await rig.press(left, 2);
    rig.expectFocused('tv-group-item-1');
    await rig.pushGroups([second(), third]);
    expect(rig.shownGroup, 'group-b');
    rig.expectFocused('tv-group-item-0');
  });

  testWidgets('分组清空又回来：按第一次打开的规则，焦点在正在用的节点上；没连接时在组上', (tester) async {
    final groups = [tvGroup('group-a', ['a0', 'a1', 'a2'], selected: 'a1'), second(), third];
    final rig = await TvProxiesRig.pump(tester, groups: groups);
    rig.expectFocused('tv-proxy-card-a1');
    await rig.pushGroups(const []);
    await rig.pushGroups(groups);
    rig.expectFocused('tv-proxy-card-a1', reason: '分组回来以后应有焦点');

    await rig.pushGroups(const []);
    await rig.disconnect();
    await rig.pushGroups(groups);
    rig.expectFocused('tv-group-item-0', reason: '分组回来以后应有焦点');
  });

  testWidgets('打开时分组还没到、之后才到：焦点落在正在用的节点上', (tester) async {
    final groups = [first, tvGroup('group-b', ['b0', 'b1'], selected: 'b1')];
    final rig = await TvProxiesRig.pump(tester, groups: const [], at: '/');
    expect(rig.focusedKey, 'home');
    await rig.go('/proxies');
    rig.group.push(chainOf(groups, 'group-b'));
    await rig.pushGroups(groups);
    rig.expectFocused('tv-proxy-card-b1', reason: '分组到了以后应有焦点');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('对话框盖着时断开：对话框里的焦点不动；关掉以后焦点回到原来的节点；原来在测速上时到正在显示的组上', (tester) async {
    final rig = await onSecond(tester);
    await rig.openDialog();
    expect(rig.focusedKey, 'dialog');
    await rig.disconnect();
    expect(rig.focusedKey, 'dialog');
    await rig.closeDialog();
    rig.expectFocused('tv-proxy-card-b1', reason: '对话框关掉以后焦点应回到原来的节点上');
    expect(rig.shownGroup, 'group-b');

    await rig.connect();
    await rig.press(up);
    expect(rig.focusedKey, 'tv-proxies-test');
    await rig.openDialog();
    await rig.disconnect();
    expect(rig.focusedKey, 'dialog');
    await rig.closeDialog();
    rig.expectFocused('tv-group-item-1', reason: '测速按不了，焦点应在正在显示的组上');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('对话框盖着、什么也没变：关掉以后焦点回到原来的节点', (tester) async {
    final rig = await onSecond(tester);
    await rig.openDialog();
    await rig.closeDialog();
    rig.expectFocused('tv-proxy-card-b1');
  });

  testWidgets('在主屏时断开：主屏的焦点不动；回到节点页时焦点在组上', (tester) async {
    final rig = await onSecond(tester);
    await rig.go('/');
    expect(rig.focusedKey, 'home');
    await rig.disconnect();
    expect(rig.focusedKey, 'home');
    await rig.go('/proxies');
    rig.expectFocused('tv-group-item-${rig.shownGroup == 'group-a' ? 0 : 1}');
  });

  testWidgets('节点还没建出来、等它建好再交焦点时弹出对话框：焦点留在对话框里', (tester) async {
    final rig = await TvProxiesRig.pump(
      tester,
      groups: [tvGroup('group-a', [for (var i = 0; i < 80; i++) 'n$i'], selected: 'n79'), second()],
    );
    await rig.press(up, 25);
    expect(rig.focusedKey, 'tv-proxies-test');
    await rig.press(left);
    rig.expectFocused('tv-group-item-0');

    await tester.sendKeyEvent(right);
    rig.showTvDialog(autofocus: false);
    await rig.settle();
    expect(rig.focusedKey, startsWith('不在任何一项上'), reason: '被对话框盖住时不抢焦点');
    await rig.closeDialog();
    expect(rig.focusedKey, anyOf('tv-proxy-card-n79', 'tv-group-item-0'));
  });

  testWidgets('正在显示的组被删掉、焦点的历史里有第一组：不经过第一组，显示的组一帧也不多换', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [first, second(), third]);
    await rig.press(left);
    rig.nodeOf('tv-group-item-2').requestFocus();
    await rig.settle();
    await rig.press(right);
    rig.expectFocused('tv-proxy-card-c0');
    rig.proxies.push([first, second()]);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(rig.shownGroup, 'group-b', reason: '第 $i 帧');
    }
    rig.expectFocused('tv-group-item-1');
  });

  testWidgets('对话框弹在这一页自己的导航里：断开时不抢焦点，关掉以后焦点回到原来的节点', (tester) async {
    final rig = await onSecond(tester);
    rig.showTvDialog(root: false);
    await rig.settle();
    expect(rig.focusedKey, 'dialog');
    await rig.disconnect();
    expect(rig.focusedKey, 'dialog');
    await rig.closeDialog(root: false);
    rig.expectFocused('tv-proxy-card-b1');
  });

  testWidgets('被顶层页面盖住时断开：那一页的焦点不动；退回来以后焦点在正在显示的组上', (tester) async {
    final rig = await onSecond(tester);
    unawaited(Navigator.of(tester.element(find.byType(ProxiesPage)), rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (c) => Scaffold(
          body: TvCard(key: const ValueKey('dialog'), autofocus: true, onActivate: () {}, child: const Text('page')),
        ),
      ),
    ));
    await rig.settle();
    expect(rig.focusedKey, 'dialog');
    await rig.disconnect();
    expect(rig.focusedKey, 'dialog');
    await rig.closeDialog();
    rig.expectFocused('tv-group-item-${rig.shownGroup == 'group-a' ? 0 : 1}');
  });

  testWidgets('在主屏时分组清空又回来：主屏的焦点不动；回到节点页时焦点在正在用的节点上', (tester) async {
    final rig = await onSecond(tester);
    await rig.go('/');
    await rig.pushGroups(const []);
    await rig.pushGroups([first, second(), third]);
    expect(rig.focusedKey, 'home');
    await rig.go('/proxies');
    rig.expectFocused('tv-proxy-card-b0');
    expect(rig.shownGroup, 'group-b');
  });

  testWidgets('在前台换了正在用的组：正看着的组和焦点都不变', (tester) async {
    final rig = await onSecond(tester);
    rig.group.push([third]);
    await rig.settle();
    expect(rig.shownGroup, 'group-b');
    rig.expectFocused('tv-proxy-card-b1');
  });
}
