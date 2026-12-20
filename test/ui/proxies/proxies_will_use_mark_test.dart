import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_rig.dart';

/// 鼠标操作的平台的节点页、没连接：主页写着「连接后使用 node-b」时，节点页里 node-b 那一行
/// 也写一行小字「连接后使用」；连上以后不写。
void main() {
  setUp(SettingsStorage.mockInit);

  Finder row(String name) => find.byWidgetPredicate((w) => w is ProxyTile && w.name == name);

  Future<ProxiesPageRig> open(WidgetTester tester, {required bool connected}) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, connected: connected);
    return rig;
  }

  testWidgets('没连接：上次用的那个节点那一行写「连接后使用」，别的行不写', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final semantics = tester.ensureSemantics();
    try {
      SettingsStorage.instance.rememberLast(profileId: 1, node: 'node-b', group: 'proxy', mode: 'Rule');
      await open(tester, connected: false);
      expect(find.descendant(of: row('node-b'), matching: find.textContaining('连接后使用')), findsOneWidget);
      expect(find.descendant(of: row('node-a'), matching: find.textContaining('连接后使用')), findsNothing);
      // 读屏也读得到：和名字读成一句
      expect(find.bySemanticsLabel(RegExp('node-b.*连接后使用')), findsOneWidget);
    } finally {
      semantics.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('上次用的是直连模式：不标', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage.instance.rememberLast(profileId: 1, node: 'node-b', group: 'proxy', mode: 'direct');
      await open(tester, connected: false);
      expect(find.textContaining('连接后使用'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('连上以后：不标', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage.instance.rememberLast(profileId: 1, node: 'node-b', group: 'proxy', mode: 'Rule');
      await open(tester, connected: true);
      expect(find.textContaining('连接后使用'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
