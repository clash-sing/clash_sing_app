import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'proxies_page_rig.dart';

/// 逐个测速时某个节点测不通：节点页上它那一块马上写「超时」，不等整组测速的估算时间；
/// 别的节点照旧。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('测不通的节点马上写「超时」，别的节点不受影响', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, connected: true);
      expect(find.text('超时'), findsNothing, reason: '前提：还没测');
      latencyVerdicts.markNodeFailed('node-b');
      await tester.pump();
      expect(find.text('超时'), findsOneWidget);
      // 换一次范围，撤下结论和它排着的到期通知
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
