import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// MainPage 对 stateWrapperVMProvider 的监听行为测试：
/// 1. 状态变为 ProxyStopped 且 errMessage 非空 → 弹出错误 SnackBar；
/// 2. 正常停止（errMessage 为 null）→ 不弹；
/// 3. 初始状态即携带错误 → 不弹（ref.listen 非立即触发，只响应后续变化）。
void main() {
  /// 视口调窄到断点 720 以下，走 mobileUI 分支（desktopUI 分支依赖 SVG asset）
  Future<_FakeStateWrapperVM> pumpMainPage(
    WidgetTester tester, {
    required StateWrapper initialState,
  }) async {
    tester.view.physicalSize = const Size(700, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fake = _FakeStateWrapperVM(initialState);
    final container = ProviderContainer(
      overrides: [stateWrapperVMProvider.overrideWith(() => fake)],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              MainPage(navigationShell: navigationShell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/', builder: (context, state) => const Scaffold()),
              ],
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          // 与生产一致：SnackBarUtil 通过全局 key 找 ScaffoldMessenger
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    return fake;
  }

  testWidgets('状态变为异常停止时弹出错误提示', (tester) async {
    final fake = await pumpMainPage(
      tester,
      initialState: StateWrapper(state: const ProxyStarted(), profileId: 1),
    );

    fake.state = StateWrapper(
      state: const ProxyStopped(errMessage: '内核启动失败'),
      profileId: 1,
    );
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('内核启动失败'), findsOneWidget);
  });

  testWidgets('正常停止不弹出提示', (tester) async {
    final fake = await pumpMainPage(
      tester,
      initialState: StateWrapper(state: const ProxyStarted(), profileId: 1),
    );

    fake.state = StateWrapper(state: const ProxyStopped(), profileId: 1);
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('初始状态即携带错误时不立即弹出', (tester) async {
    await pumpMainPage(
      tester,
      initialState: StateWrapper(
        state: const ProxyStopped(errMessage: '上次启动失败'),
        profileId: 1,
      ),
    );

    expect(find.byType(SnackBar), findsNothing);
  });
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖，状态完全由测试控制
class _FakeStateWrapperVM extends StateWrapperVM {
  _FakeStateWrapperVM(this.initialState);

  final StateWrapper initialState;

  @override
  StateWrapper build() => initialState;
}
