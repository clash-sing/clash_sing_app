import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_rig.dart';

/// 宽屏的触控设备（平板、横过来的大手机）也走带侧栏的框架。侧栏底部那一块的出现和撤掉
/// 的过渡只给鼠标操作的平台：触控的平台上这一块直接换。
void main() {
  setUp(SettingsStorage.mockInit);

  const reason = ValueKey('desktop-status-failure');

  testWidgets('平板（宽 900）：侧栏里没有那一层过渡；连接失败的原因直接出现，不是慢慢长出来', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 900);
      expect(find.byType(DesktopSidebar), findsOneWidget);
      expect(find.byType(StatusReveal), findsNothing, reason: '触控的平台上侧栏状态不应包在过渡里');
      rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
      await tester.pump();
      await tester.pump();
      // 这一帧就是最终的样子：位置和大小之后不再变
      final first = tester.getRect(find.byKey(reason));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(find.byKey(reason)), first);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.getRect(find.byKey(reason)), first);
      rig.vpn.push(const VpnState());
      await tester.pump();
      await tester.pump();
      expect(find.byKey(reason), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Windows（宽 900）：侧栏底部那一块仍有过渡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 900);
      expect(find.byType(DesktopSidebar), findsOneWidget);
      expect(find.byType(StatusReveal), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
