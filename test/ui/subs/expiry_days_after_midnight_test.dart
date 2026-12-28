import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/new_day.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/background_and_back.dart';
import '../home/desktop_home_rig.dart';
import 'subs_page_tv_harness.dart';

/// 触控的平台和电视：App 在后台过了零点，回到前台时到期的天数跟着少一天。
void main() {
  setUp(SettingsStorage.mockInit);
  tearDown(() => NewDayBuilder.clock = HomePageMobile.clock = DateTime.now);

  final expireAt = DateTime(2026, 3, 8, 12).millisecondsSinceEpoch ~/ 1000;
  int days(WidgetTester tester) => tester.widget<SubscriptionReadout>(find.byType(SubscriptionReadout).first).summary!.days;

  Future<void> overnight(WidgetTester tester, Future<void> Function() open) async {
    var now = DateTime(2026, 3, 5, 22);
    NewDayBuilder.clock = HomePageMobile.clock = () => now;
    await open();
    expect(days(tester), 3);
    await backgroundAndBack(tester, () => now = DateTime(2026, 3, 6, 8));
    expect(days(tester), 2, reason: '过了一夜回到前台，到期天数还是昨天的');
  }

  SubscriptionItemEntry entry() => SubscriptionItemEntry(
    profile: ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub', expireAt: expireAt),
    singBox: homeFixture(),
    syncStatus: SyncStatus.success,
  );

  DesktopHomeRig rigOf(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(entry: entry());
    addTearDown(rig.dispose);
    rig.vpn.push(const VpnState());
    return rig;
  }

  testWidgets('手机主页', (tester) async {
    await overnight(tester, () async {
      await tester.pumpWidget(rigOf(tester).page(phone: true));
      await tester.pumpAndSettle();
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('手机订阅页的条目', (tester) async {
    await overnight(tester, () async {
      final rig = rigOf(tester);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<ProfileCubit>.value(value: rig.profile),
            BlocProvider<SubscriptionItemCubit>.value(value: rig.subscription),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: SubscriptionItem(profileId: 1))),
          ),
        ),
      );
      await tester.pumpAndSettle();
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('电视订阅页的卡片', (tester) async {
    await overnight(tester, () async {
      final page = await pumpSubsTv(tester, ids: [1], currentId: 1, names: {1: '示例订阅'});
      page.items.put(entry());
      await tester.pump();
      await tester.pump();
    });
  });
}
