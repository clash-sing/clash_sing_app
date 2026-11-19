import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 记下收到的事件，不真的去动内核。
class _RecordingVpnBloc extends VpnBloc {
  _RecordingVpnBloc() : super(singBox: NoopFlutterSingBox());

  final List<VpnEvent> events = [];

  @override
  void add(VpnEvent event) => events.add(event);

  // ignore: invalid_use_of_visible_for_testing_member
  void push(ProxyState s) => emit(state.copyWith(proxyState: s));
}

void main() {
  // 主框架里底板上的那句提示要读「连上过没有」
  setUp(SettingsStorage.mockInit);
  testWidgets('没有订阅时按电源键：直接去添加订阅，不是只让别的控件鼓一下', (tester) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => const Scaffold())],
              ),
          ],
        ),
        GoRoute(path: AppRouter.editSub, builder: (c, s) => const Scaffold(body: Text('ADD-SUB-PAGE'))),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
        ],
        child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PowerButton));
    await tester.pumpAndSettle();

    expect(find.text('ADD-SUB-PAGE'), findsOneWidget);
  });

  testWidgets('连着的时候订阅没了（例如删掉了最后一个）：电源键仍然是断开，不变成「添加订阅」', (tester) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final vpnBloc = _RecordingVpnBloc();
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    vpnBloc.push(const ProxyStarted());

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => const Scaffold())],
              ),
          ],
        ),
        GoRoute(path: AppRouter.editSub, builder: (c, s) => const Scaffold(body: Text('ADD-SUB-PAGE'))),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
        ],
        child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PowerButton));
    await tester.pumpAndSettle();

    expect(find.text('ADD-SUB-PAGE'), findsNothing);
    expect(vpnBloc.events.whereType<VpnStopRequested>(), hasLength(1));
  });

  testWidgets('键盘弹出时底部栏留在原位（被键盘盖住），不顶上来盖住页面里的按钮', (tester) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    addTearDown(profileCubit.close);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => const Scaffold())],
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
        ],
        child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.getRect(find.byType(FloatingBar));

    // 键盘占掉下面 300
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byType(FloatingBar)), before);
  });
}
