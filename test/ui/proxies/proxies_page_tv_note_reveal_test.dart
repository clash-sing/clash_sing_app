import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import 'proxies_page_tv_shell_rig.dart';

/// 网格上面那句「为什么不能换节点」出现、换成另一句或消失时，网格的高度跟着变：
/// 拿着焦点的节点仍整个露在网格里；焦点在组上、测速上时网格不滚。
void main() {
  setUp(SettingsStorage.mockInit);

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  final nodes = [for (var i = 0; i < 60; i++) 'n$i'];
  List<ClientGroup> groups({bool selectable = true}) => [
    tvGroup('group-a', nodes, selected: 'n2', selectable: selectable),
    tvGroup('group-b', ['b0', 'b1']),
  ];

  Future<TvProxiesRig> open(WidgetTester tester, {required double scale, bool selectable = true}) async {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    return TvProxiesRig.pump(tester, groups: groups(selectable: selectable));
  }

  ScrollPosition grid(WidgetTester tester) => tester
      .state<ScrollableState>(find.descendant(of: find.byType(GridView), matching: find.byType(Scrollable)))
      .position;

  /// 一路按 ↓ 到最后一行，返回拿着焦点的那一项；这时网格滚到底
  Future<String> toLastRow(TvProxiesRig rig) async {
    for (var i = 0; i < nodes.length; i++) {
      final before = rig.focusedKey;
      await rig.press(down);
      if (rig.focusedKey == before) break;
    }
    final at = rig.focusedKey;
    rig.expectFocused(at);
    final position = grid(rig.tester);
    expect(position.pixels, position.maxScrollExtent);
    expect(position.pixels, greaterThan(0));
    return at;
  }

  void expectShown(TvProxiesRig rig, String at) {
    rig.expectFocused(at);
    expectNotClipped(rig.tester, find.byKey(ValueKey(at)));
    expect(rig.paintedFocused, [at]);
    expect(rig.shownGroup, 'group-a');
  }

  S l10nOf(WidgetTester tester) => S.of(tester.element(find.byType(ProxiesPage)));

  for (final scale in [1.0, 2.0]) {
    testWidgets('$scale 倍字号：焦点在最后一行时断开又连上，焦点留在原来的节点上，整格露出来', (tester) async {
      final rig = await open(tester, scale: scale);
      final at = await toLastRow(rig);
      final height = grid(tester).viewportDimension;
      await rig.disconnect();
      expect(find.text(l10nOf(tester).nodesNotConnectedNote), findsOneWidget);
      expect(grid(tester).viewportDimension, lessThan(height), reason: '多了一句说明，网格变矮');
      expectShown(rig, at);

      await rig.connect();
      expect(grid(tester).viewportDimension, height);
      expectShown(rig, at);
    });

    testWidgets('$scale 倍字号：焦点在最后一行时这一组变成自动选节点又变回来，整格露出来', (tester) async {
      final rig = await open(tester, scale: scale);
      final at = await toLastRow(rig);
      final height = grid(tester).viewportDimension;
      await rig.pushGroups(groups(selectable: false));
      expect(find.text(l10nOf(tester).autoGroupHint), findsOneWidget);
      expect(grid(tester).viewportDimension, lessThan(height), reason: '多了一句说明，网格变矮');
      expectShown(rig, at);

      await rig.pushGroups(groups());
      expect(grid(tester).viewportDimension, height);
      expectShown(rig, at);
    });

    testWidgets('$scale 倍字号：被对话框盖着时断开，不抢焦点；关掉以后原来的节点拿着焦点，整格露出来', (tester) async {
      final rig = await open(tester, scale: scale);
      final at = await toLastRow(rig);
      await rig.openDialog();
      await rig.disconnect();
      expect(rig.focusedKey, 'dialog');
      await rig.closeDialog();
      expectShown(rig, at);
    });

    testWidgets('$scale 倍字号：焦点在组上时断开又连上，网格不滚', (tester) async {
      final rig = await open(tester, scale: scale);
      await rig.press(left, 3);
      rig.expectFocused('tv-group-item-0');
      grid(tester).jumpTo(200);
      await rig.settle();
      await rig.disconnect();
      rig.expectFocused('tv-group-item-0');
      expect(grid(tester).pixels, 200);
      await rig.connect();
      rig.expectFocused('tv-group-item-0');
      expect(grid(tester).pixels, 200);
    });

    testWidgets('$scale 倍字号：焦点在测速上时断开，焦点到组上，网格不滚', (tester) async {
      final rig = await open(tester, scale: scale);
      // 字号大时列数少，选中的节点在第二行
      await rig.press(up, 2);
      expect(rig.focusedKey, 'tv-proxies-test');
      grid(tester).jumpTo(200);
      await rig.settle();
      await rig.disconnect();
      rig.expectFocused('tv-group-item-0');
      expect(grid(tester).pixels, 200);
    });
  }

  // 两句说明的行数：1 倍都是一行，2 倍都是两行，1.5 倍时「没连接」那句多一行
  for (final (scale, wraps) in const [(1.0, false), (1.5, true), (2.0, false)]) {
    testWidgets('$scale 倍字号：焦点在自动选节点的组的最后一行时断开又连上，整格露出来', (tester) async {
      final rig = await open(tester, scale: scale, selectable: false);
      await rig.press(right);
      final at = await toLastRow(rig);
      final height = grid(tester).viewportDimension;
      await rig.disconnect();
      expect(find.text(l10nOf(tester).nodesNotConnectedNote), findsOneWidget);
      expect(grid(tester).viewportDimension, wraps ? lessThan(height) : height);
      expectShown(rig, at);

      await rig.connect();
      expect(find.text(l10nOf(tester).autoGroupHint), findsOneWidget);
      expect(grid(tester).viewportDimension, height);
      expectShown(rig, at);
    });
  }
}
