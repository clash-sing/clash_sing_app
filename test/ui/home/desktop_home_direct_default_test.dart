import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 订阅的默认出站是直连（只有规则里写明的流量走代理组）：桌面主页下面列第一个代理组，不写「暂无节点」。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('默认出站是直连：主页列出第一个代理组的节点', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 668);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(
      entry: SubscriptionItemEntry(singBox: homeFixture(routeFinal: 'node-b'), syncStatus: SyncStatus.success),
    );
    addTearDown(rig.dispose);
    final proxies = ProxiesCubit(
      vpnBloc: rig.vpn,
      profileCubit: rig.profile,
      subscriptionItemCubit: rig.subscription,
      groupCubit: rig.group,
    );
    addTearDown(proxies.close);
    rig.vpn.push(connectedState());
    await tester.pump();
    await tester.pumpWidget(BlocProvider<ProxiesCubit>.value(value: proxies, child: rig.page(stubNodes: false)));
    await tester.pumpAndSettle();
    expect(tester.widget<ProxiesPageMobile>(find.byType(ProxiesPageMobile)).group, 'proxy');
    expect(find.text('暂无节点'), findsNothing);
    expect(find.text('node-c'), findsWidgets);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
