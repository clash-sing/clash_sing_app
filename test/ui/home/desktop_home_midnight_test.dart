import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：应用一直开着、停在主页过了零点，到期的天数要跟着少一天。
void main() {
  setUp(SettingsStorage.mockInit);
  tearDown(() => HomePageMobile.clock = DateTime.now);

  Future<void> open(WidgetTester tester, VpnState state) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(
      entry: SubscriptionItemEntry(
        profile: ProfileEntry(
          id: 1,
          userOrder: 0,
          name: '示例订阅',
          url: 'https://example.com/sub',
          expireAt: DateTime(2026, 3, 8, 12).millisecondsSinceEpoch ~/ 1000,
        ),
        singBox: homeFixture(),
        syncStatus: SyncStatus.success,
      ),
    );
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
  }

  for (final (name, state) in [('已连接', connectedState()), ('没连接', const VpnState())]) {
    testWidgets('$name：过了零点，到期的天数少一天', (tester) async {
      var now = DateTime(2026, 3, 5, 23, 58, 30);
      HomePageMobile.clock = () => now;
      await open(tester, state);
      expect(find.textContaining('3 天后到期'), findsOneWidget);

      now = DateTime(2026, 3, 6, 0, 0, 30);
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
      expect(find.textContaining('3 天后到期'), findsNothing, reason: '$name：过了零点，到期天数还是前一天的');
      expect(find.textContaining('2 天后到期'), findsOneWidget);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
  }

  testWidgets('触控的平台不定时看日期', (tester) async {
    var reads = 0;
    HomePageMobile.clock = () {
      reads++;
      return DateTime(2026, 3, 5, 23, 59, 30);
    };
    await open(tester, connectedState());
    reads = 0;
    await tester.pump(const Duration(minutes: 3));
    expect(reads, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
