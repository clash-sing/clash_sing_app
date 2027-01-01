import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey, scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/home/helper_update_gate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 可控的插件 facade fake：只覆写 helper 更新门需要的两个方法。
class FakeSingBox extends FlutterSingBox {
  FakeSingBox({this.pending = false, this.restartResult = true});

  /// hasPendingHelperUpdate 的返回值。
  bool pending;
  /// restartService 的返回值。
  bool restartResult;
  /// restartService 被调用次数。
  int restartCalls = 0;
  /// 非空时 hasPendingHelperUpdate 先挂在此门上，供测试控制检测时序
  /// （模拟真机 status CLI 子进程的异步间隙）。
  Completer<void>? pendingGate;
  /// 非空时 restartService 先挂在此门上，供测试控制重启时序
  /// （模拟 UAC + 服务重启的窗口期）。
  Completer<void>? restartGate;

  @override
  Future<bool> hasPendingHelperUpdate() async {
    if (pendingGate != null) await pendingGate!.future;
    return pending;
  }

  @override
  Future<bool> restartService() async {
    restartCalls += 1;
    if (restartGate != null) await restartGate!.future;
    return restartResult;
  }
}

/// 记录 refresh 调用次数的 spy（不触达真实服务查询）。
class SpyServiceCubit extends WindowsServiceCubit {
  SpyServiceCubit() : super();

  /// refresh 被外部调用的次数（构造期那次已扣除）。
  int refreshCalls = 0;

  @override
  Future<void> refresh() async {
    refreshCalls += 1;
  }
}

/// 这块对话框和它的两颗键。
const panel = ValueKey('helper-panel');
const ok = ValueKey('panel-ok');
const cancel = ValueKey('panel-cancel');

void main() {
  late FakeSingBox fakeSingBox;
  late SpyServiceCubit spyCubit;

  setUp(() async {
    // get_it 的 reset() 返回 Future：不 await 的话清理动作会排程到注册之后
    // 执行，把刚注册的 fake 清掉（曾导致 gate 静默失败、用例假通过/假失败）
    await sl.reset();
    // 上一个用例可能开着对话框就结束了
    DesktopDialogRoute.open.value = 0;
    fakeSingBox = FakeSingBox();
    sl.registerSingleton<FlutterSingBox>(fakeSingBox);
    // WindowsServiceCubit 构造内部即 refresh 一次，构造后清零再交给测试断言；
    // gate 的服务状态刷新走 get_it，故 spy 需注册进去
    spyCubit = SpyServiceCubit()..refreshCalls = 0;
    sl.registerSingleton<WindowsServiceCubit>(spyCubit);
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<WindowsServiceCubit>.value(
        value: spyCubit,
        // 宿主复刻 main.dart 的真实类型体系：material_ui 的 MaterialApp +
        // fork 版 GlobalMaterialLocalizations.delegates（gate 的 showDialog
        // 走 fork 类型，官方 material 的宿主测不出真机的类型分裂问题）
        child: MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          localizationsDelegates: [
            S.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => FilledButton(
                  // isWindows 注入 true：宿主可能在非 Windows 机器上跑测试，
                  // 真实平台判定会短路整个 gate，断言全部静默跳过
                  onPressed: () => ensureHelperUpdated(isWindows: () => true),
                  child: const Text('trigger'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('无待生效更新：不弹框、不重启、不刷新服务状态', (tester) async {
    fakeSingBox.pending = false;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(fakeSingBox.restartCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('命中且确认重启：对话框进入等待态，完成后关闭并刷新', (tester) async {
    fakeSingBox.pending = true;
    fakeSingBox.restartGate = Completer<void>();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsOneWidget);
    expect(DesktopDialogRoute.open.value, 1, reason: '顶条看这个数跟着压暗');
    await tester.tap(find.byKey(ok));
    await tester.pump();
    // 重启进行中：对话框保持打开、进入等待态（按钮消失）
    expect(fakeSingBox.restartCalls, 1);
    expect(find.byKey(panel), findsOneWidget);
    expect(find.byKey(ok), findsNothing);
    expect(find.byKey(cancel), findsNothing);
    // 标题换成正在更新，写着要点「是」，读屏会播报；不放转圈（没有显卡时它占满处理器，更新反而慢下来）
    expect(find.text('System service update available'), findsNothing);
    expect(tester.takeAnnouncements().map((a) => a.message), ['Updating system service\nChoose Yes in the Windows prompt, then wait.']);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    // 重启完成：对话框关闭
    fakeSingBox.restartGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(spyCubit.refreshCalls, 1);
  });

  test('等待时的标题说正在做什么', () {
    const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    expect(lookupS(const Locale('zh')).helperUpdateRestarting, '正在更新系统服务');
    expect(lookupS(hant).helperUpdateRestarting, '正在更新系統服務');
    expect(lookupS(const Locale('en')).helperUpdateRestarting, 'Updating system service');
  });

  testWidgets('重启等待期间点击对话框外部不会误关', (tester) async {
    fakeSingBox.pending = true;
    fakeSingBox.restartGate = Completer<void>();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ok));
    await tester.pump();
    // 点 barrier（对话框外区域）
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(find.byKey(panel), findsOneWidget);
    // 完成后正常关闭
    fakeSingBox.restartGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
  });

  testWidgets('命中但点跳过：不重启、不刷新，连接放行', (tester) async {
    fakeSingBox.pending = true;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(cancel));
    await tester.pumpAndSettle();
    expect(fakeSingBox.restartCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('restartService 失败：不抛异常、仍刷新并放行（降级用旧版）', (tester) async {
    fakeSingBox.pending = true;
    fakeSingBox.restartResult = false;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ok));
    await tester.pumpAndSettle();
    expect(fakeSingBox.restartCalls, 1);
    expect(spyCubit.refreshCalls, 1);
    // 说一声没有更新成，接下来用的是原来的版本
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text(lookupS(const Locale('en')).helperUpdateNotDone)),
      findsOneWidget,
    );
  });

  testWidgets('更新成功、点「本次跳过」：都不出提示条', (tester) async {
    fakeSingBox.pending = true;
    await pumpHost(tester);
    for (final key in [ok, cancel]) {
      await tester.tap(find.text('trigger'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    }
  });

  test('没有更新成时的那一句：说清这次用的是哪个版本', () {
    const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    expect(lookupS(const Locale('zh')).helperUpdateNotDone, '系统服务没有更新，这次先用原来的版本连接');
    expect(lookupS(hant).helperUpdateNotDone, '系統服務沒有更新，這次先用原來的版本連線');
    expect(lookupS(const Locale('en')).helperUpdateNotDone, 'The system service wasn’t updated. Using the previous version this time');
  });

  testWidgets('检测期间调用点被移除：对话框仍经 root navigator 弹出（真机回归）', (tester) async {
    // 真机 bug：hasPendingHelperUpdate 的异步间隙（status CLI 子进程）里调用点
    // element 失活，showDialog 用其 context 时 Localizations 查找失效而炸；
    // 对话框必须改用 root navigator 的 context（不依赖调用点存活）
    fakeSingBox.pending = true;
    fakeSingBox.pendingGate = Completer<void>();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pump(); // gate 进入 await hasPendingHelperUpdate
    // 模拟检测期间调用点页面被移除（整树替换，旧 element 失活）
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: Center(child: Text('empty'))),
      ),
    );
    fakeSingBox.pendingGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsOneWidget);
    await tester.tap(find.byKey(ok));
    await tester.pumpAndSettle();
    expect(fakeSingBox.restartCalls, 1);
  });
}
