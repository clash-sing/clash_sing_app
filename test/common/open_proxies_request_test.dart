import 'dart:async';

import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/open_proxies_request.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart';
import 'package:clash_sing_app/src/ui/main/mobile/main_page_mobile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/noop_flutter_sing_box.dart';
import '../ui/main/shell_rig.dart';

/// 安卓通知上的「选节点」：App 已经在运行时，原生侧推来请求，切到节点页。
void main() {
  const channel = MethodChannel(openProxiesChannel);

  Future<GoRouter> pumpApp(WidgetTester tester, {required bool pageCanLeave}) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: navigatorKey,
      routes: [
        GoRoute(path: AppRouter.home, builder: (_, _) => const Text('主页')),
        GoRoute(path: AppRouter.proxies, builder: (_, _) => const Text('节点页')),
        GoRoute(
          path: AppRouter.log,
          builder: (_, _) => PopScope(canPop: pageCanLeave, child: const Text('盖着的页')),
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(() => channel.setMethodCallHandler(null));
    listenOpenProxies(router);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    return router;
  }

  Future<void> request(WidgetTester tester, [String method = 'openProxies']) async {
    // 不等它处理完：页面拦下返回时要等下一帧
    unawaited(
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method)),
        (_) {},
      ),
    );
    await tester.pumpAndSettle();
  }

  NavigatorState navigatorKeyOf(WidgetTester tester) => tester.state<NavigatorState>(find.byType(Navigator).first);

  testWidgets('从主页切到节点页', (tester) async {
    await pumpApp(tester, pageCanLeave: true);
    await request(tester);
    expect(find.text('节点页'), findsOneWidget);
  });

  testWidgets('点「VPN 已断开」的通知：从别的页回到主页', (tester) async {
    final router = await pumpApp(tester, pageCanLeave: true);
    router.go(AppRouter.proxies);
    router.push(AppRouter.log);
    await tester.pumpAndSettle();
    await request(tester, 'openHome');
    expect(find.text('主页'), findsOneWidget);
    expect(find.text('盖着的页'), findsNothing);
  });

  testWidgets('盖着能离开的页：关掉它，切到节点页', (tester) async {
    final router = await pumpApp(tester, pageCanLeave: true);
    router.push(AppRouter.log);
    await tester.pumpAndSettle();
    await request(tester);
    expect(find.text('节点页'), findsOneWidget);
    expect(find.text('盖着的页'), findsNothing);
  });

  testWidgets('盖着没保存的表单（不让离开）：留在原处', (tester) async {
    final router = await pumpApp(tester, pageCanLeave: false);
    router.push(AppRouter.log);
    await tester.pumpAndSettle();
    await request(tester);
    expect(find.text('盖着的页'), findsOneWidget);
    expect(find.text('节点页'), findsNothing);
  });

  testWidgets('正在多选的页（第一次返回只退出多选）：点一次通知就切到节点页', (tester) async {
    await pumpApp(tester, pageCanLeave: true);
    var selecting = true;
    navigatorKeyOf(tester).push(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (context, setState) => PopScope(
            canPop: !selecting,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(() => selecting = false);
            },
            child: const Text('正在多选'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await request(tester);
    expect(find.text('正在多选'), findsNothing);
    expect(find.text('节点页'), findsOneWidget);
  });

  testWidgets('正在保存的表单（第一次返回只取消保存）：接着问要不要放弃；选了留下就不再问', (tester) async {
    await pumpApp(tester, pageCanLeave: true);
    var saving = true;
    var questions = 0;
    navigatorKeyOf(tester).push(
      MaterialPageRoute<void>(
        builder: (_) => Builder(
          builder: (context) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (saving) {
                saving = false;
                return;
              }
              questions++;
              showDialog<void>(context: context, builder: (_) => const Text('放弃修改？'));
            },
            child: const Text('表单'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await request(tester);
    expect(find.text('放弃修改？'), findsOneWidget);
    navigatorKeyOf(tester).pop();
    await tester.pumpAndSettle();
    expect(find.text('表单'), findsOneWidget);
    expect(find.text('放弃修改？'), findsNothing);
    expect(questions, 1);
    expect(find.text('节点页'), findsNothing);
  });

  group('在主框架里', () {
    late ShellRig rig;
    late LogCubit logs;
    setUp(() {
      SettingsStorage.mockInit();
      rig = ShellRig();
      final singBox = NoopFlutterSingBox();
      logs = LogCubit(singBox: singBox);
      DesktopLog.cubit = logs;
      sl
        ..registerSingleton<VpnBloc>(rig.vpn)
        ..registerSingleton<FlutterSingBox>(singBox);
    });
    tearDown(() async {
      channel.setMethodCallHandler(null);
      await sl.reset(dispose: false);
      DesktopLog.cubit = null;
      await logs.close();
      await rig.dispose();
    });

    int branch(WidgetTester tester) =>
        tester.widget<MainPageDesktop>(find.byType(MainPageDesktop, skipOffstage: false)).navigationShell.currentIndex;

    /// 宽屏的主框架（侧栏那一种），先停在 [path]，[openLogs] 时再从侧栏打开日志。
    Future<void> pumpWide(WidgetTester tester, {required String path, required bool openLogs}) async {
      await rig.pump(tester, width: 1000);
      final router = GoRouter.of(tester.element(find.byType(MainPageDesktop)));
      listenOpenProxies(router);
      router.go(path);
      await tester.pumpAndSettle();
      if (openLogs) {
        await tester.tap(find.text('日志'));
        await tester.pumpAndSettle();
        expect(find.byType(LogPage), findsOneWidget);
      }
    }

    void expectProxiesShown(WidgetTester tester) {
      expect(find.byType(LogPage), findsNothing, reason: '日志页还盖着节点页');
      expect(branch(tester), MainPageDesktop.proxiesBranch);
    }

    for (final (path, where) in [(AppRouter.home, '主页'), (AppRouter.proxies, '节点页')]) {
      testWidgets('宽屏从$where打开了日志：收起日志，看到节点页', (tester) async {
        await pumpWide(tester, path: path, openLogs: true);
        await request(tester);
        expectProxiesShown(tester);
      });

      testWidgets('宽屏没开日志，在$where：看到节点页', (tester) async {
        await pumpWide(tester, path: path, openLogs: false);
        await request(tester);
        expectProxiesShown(tester);
      });

      testWidgets('托盘的「选节点」，从$where打开了日志：收起日志，看到节点页', (tester) async {
        await pumpWide(tester, path: path, openLogs: true);
        desktopProxiesRequest.value++;
        await tester.pumpAndSettle();
        expectProxiesShown(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

    testWidgets('宽屏开着日志，点「VPN 已断开」的通知：收起日志，看到主页', (tester) async {
      await pumpWide(tester, path: AppRouter.proxies, openLogs: true);
      await request(tester, 'openHome');
      expect(find.byType(LogPage), findsNothing, reason: '日志页还盖着主页');
      expect(branch(tester), MainPageDesktop.homeBranch);
    });

    testWidgets('宽屏盖着没保存的表单：再问一次仍不让离开就留下，日志和分支都不动', (tester) async {
      await pumpWide(tester, path: AppRouter.home, openLogs: true);
      var asked = 0;
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) => asked += didPop ? 0 : 1,
            child: const Scaffold(body: Text('没保存的表单')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await request(tester);
      expect(find.text('没保存的表单'), findsOneWidget);
      expect(asked, 2);
      navigatorKey.currentState!.popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
      expect(find.byType(LogPage), findsOneWidget);
      expect(branch(tester), MainPageDesktop.homeBranch);
    });

    testWidgets('手机宽度：切到节点页', (tester) async {
      await rig.pump(tester, width: 400);
      listenOpenProxies(GoRouter.of(tester.element(find.byType(MainPageMobile))));
      await request(tester);
      expect(
        tester.widget<MainPageMobile>(find.byType(MainPageMobile)).navigationShell.currentIndex,
        MainPageDesktop.proxiesBranch,
      );
    });
  });
}
