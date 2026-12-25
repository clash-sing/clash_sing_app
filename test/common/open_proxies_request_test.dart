import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/open_proxies_request.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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

  Future<void> request(WidgetTester tester) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('openProxies')),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  testWidgets('从主页切到节点页', (tester) async {
    await pumpApp(tester, pageCanLeave: true);
    await request(tester);
    expect(find.text('节点页'), findsOneWidget);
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
}
