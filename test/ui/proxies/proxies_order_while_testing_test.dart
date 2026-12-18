import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/tv/proxies_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';

/// 按延迟排序时测速：结果一个一个回来，列表在测速期间保持原来的顺序（边测边重排，点下去的
/// 可能是刚挪过来的另一个节点），测完再排一次。
class _Proxies extends ProxiesCubit {
  _Proxies(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  void show(Map<String, int> delays) {
    final items = [
      for (final e in delays.entries)
        ClientGroupItem(tag: e.key, type: OutboundType.socks, urlTestTime: 1, urlTestDelay: e.value),
    ];
    emit(
      ProxiesState(
        groups: [
          ClientGroup(tag: 'proxy', type: OutboundType.selector, selectable: true, selected: 'node-a', isExpand: false, items: items),
        ],
        groupItems: items.toSet(),
      ),
    );
  }
}

void main() {
  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
  });

  for (final (name, page) in [('手机', const ProxiesPageMobile() as Widget), ('电视', const ProxiesPageTv() as Widget)]) {
    testWidgets('$name节点页：测速期间顺序不动，测完重排', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 720);
      addTearDown(tester.view.reset);
      final vpn = RecordingVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
      final items = SubscriptionItemCubit();
      final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
      final proxies = _Proxies(vpn, profile, items)..show({'node-a': 10, 'node-b': 20});
      addTearDown(() async {
        await proxies.close();
        await profile.close();
        await items.close();
        await vpn.close();
      });
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: vpn),
            BlocProvider<ProfileCubit>.value(value: profile),
            BlocProvider<ProxiesCubit>.value(value: proxies),
            // 电视节点页打开时先显示正在用的节点所在的组：从选中链路取
            BlocProvider<GroupCubit>(
              create: (_) => GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
            ),
          ],
          child: MaterialApp(
            theme: lightTheme,
            locale: const Locale('zh'),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            home: Scaffold(body: page),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 排在前面：先比行，同一行比左右
      bool aFirst() {
        final a = tester.getTopLeft(find.text('node-a').last);
        final b = tester.getTopLeft(find.text('node-b').last);
        return a.dy != b.dy ? a.dy < b.dy : a.dx < b.dx;
      }

      expect(aFirst(), isTrue, reason: '前提：node-a 延迟低，排在前面');
      latencyVerdicts.beginRound();
      proxies.show({'node-a': 90, 'node-b': 20});
      await tester.pumpAndSettle();
      expect(aFirst(), isTrue, reason: '测速期间列表重排了');
      latencyVerdicts.endRound();
      await tester.pumpAndSettle();
      expect(aFirst(), isTrue, reason: '最后一批延迟还没推到界面就重排了，推到以后还要再排一次');
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(aFirst(), isFalse, reason: '测完没有重排');
    });
  }
}
