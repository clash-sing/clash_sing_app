import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_tv_shell_rig.dart';

/// 现在不能换节点时（没连接、这一组自动选节点）节点仍能用遥控器逐格看完：焦点进得了网格、
/// 网格跟着滚；按确认键不换节点，上面那句说明晃一下。
void main() {
  setUp(SettingsStorage.mockInit);

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;
  const ok = LogicalKeyboardKey.select;

  final nodes = [for (var i = 0; i < 60; i++) 'n$i'];
  List<ClientGroup> groups({bool selectable = true}) => [
    tvGroup('group-a', nodes, selected: 'n2', selectable: selectable),
    tvGroup('group-b', ['b0', 'b1']),
  ];

  S l10nOf(WidgetTester tester) => S.of(tester.element(find.byType(ProxiesPage)));

  Finder noteOf(WidgetTester tester, {required bool connected}) =>
      find.text(connected ? l10nOf(tester).autoGroupHint : l10nOf(tester).nodesNotConnectedNote);

  for (final connected in [false, true]) {
    final what = connected ? '自动选节点的组' : '没连接';

    Future<TvProxiesRig> open(WidgetTester tester) async {
      final rig = await TvProxiesRig.pump(tester, groups: groups(selectable: !connected), connected: connected);
      rig.expectFocused('tv-group-item-0', reason: '没有能选的节点时，打开焦点仍在组上');
      return rig;
    }

    testWidgets('$what：从组按 → 落在选中的节点上，一路按 ↓ 看得到最后一个节点，按 ← 回到组', (tester) async {
      final rig = await open(tester);
      expect(find.byKey(const ValueKey('tv-proxy-card-n59')), findsNothing, reason: '最后一个节点在首屏以外');
      await rig.press(right);
      rig.expectFocused('tv-proxy-card-n2');
      for (var i = 0; i < nodes.length && rig.focusedKey != 'tv-proxy-card-n59'; i++) {
        final before = rig.focusedKey;
        await rig.press(down);
        rig.expectFocused(rig.focusedKey);
        if (rig.focusedKey == before) await rig.press(right);
      }
      rig.expectFocused('tv-proxy-card-n59');
      await rig.press(left, 4);
      rig.expectFocused('tv-group-item-0');
      expect(rig.shownGroup, 'group-a');
    });

    testWidgets('$what：节点不带底色，拿到焦点时有描边；按确认键不换节点，说明晃一下，焦点不动', (tester) async {
      final rig = await open(tester);
      await rig.press(right, 2);
      rig.expectFocused('tv-proxy-card-n3');
      final surface = tester.widget<TvSurface>(
        find.descendant(of: find.byKey(const ValueKey('tv-proxy-card-n3')), matching: find.byType(TvSurface)),
      );
      expect(surface.color!.a, 0);
      expect(surface.focused, isTrue);

      final note = noteOf(tester, connected: connected);
      final still = tester.getTopLeft(note);
      expect(find.ancestor(of: note, matching: find.byType(Shake)), findsOneWidget);
      await tester.sendKeyEvent(ok);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopLeft(note).dx, isNot(still.dx));
      await rig.settle();
      expect(tester.getTopLeft(note), still);
      expect(rig.proxies.picked, isEmpty);
      rig.expectFocused('tv-proxy-card-n3');
    });
  }

  testWidgets('系统关了动画：说明不晃，用提示条写出来', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final rig = await TvProxiesRig.pump(tester, groups: groups(), connected: false);
    await rig.press(right);
    final note = noteOf(tester, connected: false);
    expect(note, findsOneWidget);
    await rig.press(ok);
    expect(note, findsNWidgets(2));
    expect(rig.proxies.picked, isEmpty);
    await tester.pump(const Duration(seconds: 13));
    await rig.settle();
  });

  testWidgets('没连接：最上一行按 ↑ 停住（测速按不了）', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(), connected: false);
    await rig.press(right);
    await rig.press(up);
    rig.expectFocused('tv-proxy-card-n2');
  });

  testWidgets('自动选节点的组：最上一行按 ↑ 到测速，再按 ↓ 回到原来的节点', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups(selectable: false));
    await rig.press(right);
    await rig.press(up);
    expect(rig.focusedKey, 'tv-proxies-test');
    await rig.press(down);
    rig.expectFocused('tv-proxy-card-n2');
  });

  testWidgets('焦点在节点上时断开：留在原来的节点上，按确认键不换节点；连回来以后按确认键就换', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups());
    await rig.press(down, 8);
    final at = rig.focusedKey;
    await rig.disconnect();
    rig.expectFocused(at);
    expect(rig.paintedFocused, [at]);
    await rig.press(ok);
    expect(rig.proxies.picked, isEmpty);

    await rig.connect();
    rig.expectFocused(at);
    await rig.press(ok);
    expect(rig.proxies.picked, [('group-a', at.split('-').last)]);
  });

  testWidgets('空的组：从组按 → 到测速；没连接时停在组上', (tester) async {
    for (final connected in [true, false]) {
      final rig = await TvProxiesRig.pump(tester, groups: [tvGroup('group-a', const [])], connected: connected);
      await rig.press(right);
      expect(rig.focusedKey, connected ? 'tv-proxies-test' : 'tv-group-item-0');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('左右两栏对齐：第一个组和测速胶囊同高，第二个组和第一排节点同高', (tester) async {
    await TvProxiesRig.pump(tester, groups: groups());
    double top(Finder f) => tester.getRect(f).top;
    Finder key(String k) => find.byKey(ValueKey(k));
    expect(top(key('tv-proxies-test')), top(key('tv-group-item-0')));
    expect(top(key('tv-proxy-card-n0')), top(key('tv-group-item-1')));
  });
}
