import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_flutter_sing_box.dart';
import '../helpers/noop_flutter_sing_box.dart';

/// 手机端空状态测试：没有数据的页面要说明原因并给出下一步，不留白屏。
/// 1. 节点页没连接（还没有代理组）：写明连接后才能看到；
/// 2. 订阅页没有订阅：有一块「还没有订阅」，点它去添加。
void main() {
  final openedDbs = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  void usePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpProxies(WidgetTester tester, {required int profileId, bool connected = false}) async {
    usePhoneViewport(tester);
    final fake = FakeFlutterSingBox();
    final vpnBloc = VpnBloc(singBox: fake);
    addTearDown(() async {
      await vpnBloc.close();
      await fake.dispose();
    });
    if (connected) {
      vpnBloc.add(const VpnInitRequested());
      await tester.runAsync(() => pumpEventQueue());
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
    }
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: profileId);
    addTearDown(profileCubit.close);
    final proxiesCubit = _EmptyProxiesCubit();
    addTearDown(proxiesCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<ProxiesCubit>.value(value: proxiesCubit),
        ],
        child: MaterialApp(
          home: const ProxiesPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  Future<void> pumpEmptySubs(WidgetTester tester) async {
    usePhoneViewport(tester);
    await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      final profiles = ProfileRepository(db: db);
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      openedDbs.add(db);
    });
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);
    final subsCubit = SubsCubit();
    addTearDown(subsCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<SubscriptionItemCubit>.value(value: subscriptionItemCubit),
          BlocProvider<SubsCubit>.value(value: subsCubit),
        ],
        child: MaterialApp(
          home: const SubsPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('节点页：一个订阅都没有时写「暂无节点，导入订阅后显示在这里」，不说「按电源键连接」', (tester) async {
    await pumpProxies(tester, profileId: 0);

    expect(find.text('No proxies yet'), findsOneWidget);
    expect(find.text('Proxies appear here after you import a subscription.'), findsOneWidget);
    expect(find.text('Connect to see proxies'), findsNothing);
  });

  testWidgets('节点页：有订阅、没连接、没有代理组时写明「连接后才能看到节点」，不留白屏', (tester) async {
    await pumpProxies(tester, profileId: 1);

    expect(find.byKey(const ValueKey('proxies-offline')), findsOneWidget);
    expect(find.text('Connect to see proxies'), findsOneWidget);
  });

  testWidgets('节点页：连上了但配置里没有代理组时写「暂无节点」，不留白屏，也不再说「连接后才能看到」', (tester) async {
    await pumpProxies(tester, profileId: 1, connected: true);

    expect(find.text('No proxies yet'), findsOneWidget);
    expect(find.text('Connect to see proxies'), findsNothing);
  });

  testWidgets('订阅页：没有订阅时有一块「还没有订阅」，点它去添加', (tester) async {
    await pumpEmptySubs(tester);

    expect(find.text('No subscriptions yet'), findsOneWidget);
    expect(find.text('Paste the link from your provider to connect'), findsOneWidget);
    expect(find.byKey(const ValueKey('empty-tile')), findsOneWidget);
  });
}

/// 没有任何分组的 ProxiesCubit 替身。
class _EmptyProxiesCubit extends ProxiesCubit {
  _EmptyProxiesCubit()
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          initialProfileId: 0,
        ),
        subscriptionItemCubit: SubscriptionItemCubit(),
        groupCubit: GroupCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          profileCubit: ProfileCubit(
            vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
            initialProfileId: 0,
          ),
          subscriptionItemCubit: SubscriptionItemCubit(),
        ),
      );

  @override
  ProxiesState get state => ProxiesState.empty;
}
