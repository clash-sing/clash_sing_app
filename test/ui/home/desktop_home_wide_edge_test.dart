import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、窗口很宽（最大化）：下面的模式那一排和节点表停在最宽的表宽处，
/// 上面的「断开」也停在同一条右边线上，不是一个顶到窗口右边、一个停在中间。
void main() {
  setUp(SettingsStorage.mockInit);

  for (final width in [1000.0, 1600.0]) {
    testWidgets('已连接、内容宽 $width：「断开」和出口那一段的右边对齐', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);
        final rig = DesktopHomeRig();
        addTearDown(rig.dispose);
        rig.vpn.push(connectedState());
        await tester.pump();
        await tester.pumpWidget(rig.page());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final disconnect = tester.getRect(find.byKey(const ValueKey('home-disconnect')));
        final status = tester.getRect(find.byKey(const ValueKey('home-status')));
        expect(
          (disconnect.right - status.right).abs(),
          lessThanOrEqualTo(2),
          reason: '断开 ${disconnect.right}，出口那一排 ${status.right}',
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
