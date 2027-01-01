import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';

/// 分支页面的内容区：量它就知道页面让开键盘以后还剩多高。
const pageBodyKey = ValueKey('page-body');

/// 主框架（按窗口宽度走底部栏或侧栏），五个分支都是空页面。
class ShellRig {
  ShellRig({int profileId = 1}) {
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: profileId);
  }

  final vpn = RecordingVpnBloc();
  late final ProfileCubit profile;

  Future<void> dispose() async {
    await profile.close();
    await vpn.close();
  }

  /// [builder] 是 `MaterialApp.builder`：要看窗口最外层的东西时给（见 main.dart）。
  /// [proxies]：连着时侧栏写当前节点，要给它。[theme] 不给就是浅色、没连上的那一份。
  Future<void> pump(
    WidgetTester tester, {
    required double width,
    double height = 700,
    TransitionBuilder? builder,
    HomeProxiesCubit? proxies,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: path,
                    builder: (c, s) => const Scaffold(
                      backgroundColor: Colors.transparent,
                      body: SizedBox.expand(key: pageBodyKey),
                    ),
                  ),
                ],
              ),
          ],
        ),
        GoRoute(
          path: AppRouter.editSub,
          builder: (c, s) => Scaffold(
            body: Text(int.tryParse(s.pathParameters['id'] ?? '') == null ? '添加订阅的页' : '编辑订阅的页'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          VpnBlocProvider.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          if (proxies != null) BlocProvider<HomeProxiesCubit>.value(value: proxies),
        ],
        child: MaterialApp.router(
          theme: theme ?? lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          builder: builder,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}
