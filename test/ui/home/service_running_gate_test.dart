import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/home/service_running_gate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 可控的插件 facade fake：只覆写服务运行门需要的两个方法。
class FakeSingBox extends FlutterSingBox {
  FakeSingBox({this.status = WindowsServiceStatus.running, this.startResult = true});

  /// queryServiceStatus 的返回值。
  WindowsServiceStatus status;
  /// startService 的返回值。
  bool startResult;
  /// startService 被调用次数。
  int startCalls = 0;
  /// 非空时 queryServiceStatus 先挂在此门上，供测试控制检测时序
  /// （模拟真机 status CLI 子进程的异步间隙）。
  Completer<void>? statusGate;
  /// 非空时 startService 先挂在此门上，供测试控制启动时序
  /// （模拟 UAC 确认 + 服务启动轮询的窗口期）。
  Completer<void>? startGate;
  /// 非空时 queryServiceStatus 抛出该异常（模拟检测链路异常降级）。
  Object? statusError;

  @override
  Future<WindowsServiceStatus> queryServiceStatus() async {
    if (statusGate != null) await statusGate!.future;
    if (statusError != null) throw statusError!;
    return status;
  }

  @override
  Future<bool> startService() async {
    startCalls += 1;
    if (startGate != null) await startGate!.future;
    return startResult;
  }
}

/// 记录 refresh 调用次数的 spy（不触达真实服务查询）。
class SpyServiceCubit extends WindowsServiceCubit {
  SpyServiceCubit() : super();

  /// refresh 被外部调用的次数（构造期那次已扣除）。
  int refreshCalls = 0;

  /// install 被调用的次数。
  int installCalls = 0;

  @override
  Future<void> refresh() async {
    refreshCalls += 1;
  }

  @override
  Future<bool> install() async {
    installCalls += 1;
    return true;
  }
}

/// 要弹对话框之前调用的回调（从托盘发起连接时用它把窗口叫出来）；测试里换。
Future<void> Function()? beforePrompt;

/// 这块对话框和它的两颗键。
const panel = ValueKey('service-panel');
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
                  onPressed: () => ensureServiceRunning(isWindows: () => true, beforePrompt: beforePrompt),
                  child: const Text('trigger'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('要弹对话框时先调 beforePrompt（把收在托盘里的窗口叫出来）；不用弹时不调', (tester) async {
    var calls = 0;
    var dialogShownAtCall = true;
    beforePrompt = () async {
      calls++;
      dialogShownAtCall = find.byKey(panel).evaluate().isNotEmpty;
    };
    addTearDown(() => beforePrompt = null);

    fakeSingBox.status = WindowsServiceStatus.running;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(calls, 0);

    fakeSingBox.status = WindowsServiceStatus.stopped;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(dialogShownAtCall, isFalse, reason: '回调要在对话框出现之前');
    expect(find.byKey(panel), findsOneWidget);
  });

  testWidgets('服务运行中：不弹框、不启动、不刷新服务状态', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.running;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(fakeSingBox.startCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('检测结果不可信（unknown/error）：放行不弹框', (tester) async {
    const others = [
      WindowsServiceStatus.unknown,
      WindowsServiceStatus.error,
    ];
    for (final status in others) {
      fakeSingBox.status = status;
      await pumpHost(tester);
      await tester.tap(find.text('trigger'));
      await tester.pumpAndSettle();
      expect(find.byKey(panel), findsNothing, reason: '状态 $status 不应弹恢复对话框');
      expect(fakeSingBox.startCalls, 0);
      expect(spyCubit.refreshCalls, 0);
    }
  });

  group('没有检测到系统服务（notInstalled）', () {
    late bool returned;

    Future<void> trigger(WidgetTester tester) async {
      returned = false;
      fakeSingBox.status = WindowsServiceStatus.notInstalled;
      await tester.pumpWidget(
        BlocProvider<WindowsServiceCubit>.value(
          value: spyCubit,
          child: MaterialApp(
            navigatorKey: navigatorKey,
            locale: const Locale('zh'),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            home: Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    await ensureServiceRunning(isWindows: () => true, beforePrompt: beforePrompt);
                    returned = true;
                  },
                  child: const Text('trigger'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('trigger'));
      await tester.pumpAndSettle();
    }

    testWidgets('连接前问装不装（启动时点过「以后再说」也能在这里装）；先把窗口叫出来', (tester) async {
      var calls = 0;
      beforePrompt = () async => calls++;
      addTearDown(() => beforePrompt = null);
      await trigger(tester);
      expect(calls, 1);
      expect(find.text('以后再说'), findsOneWidget);
      expect(find.text('安装服务'), findsOneWidget);
      expect(returned, isFalse, reason: '对话框关掉以前不往下走');
      expect(fakeSingBox.startCalls, 0, reason: '没装的服务不去启动');
    });

    testWidgets('点「以后再说」：关掉、不装，返回后接着连接', (tester) async {
      await trigger(tester);
      await tester.tap(find.text('以后再说'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('service-install-panel')), findsNothing);
      expect(spyCubit.installCalls, 0);
      expect(returned, isTrue);
    });

    testWidgets('点「安装服务」：经 WindowsServiceCubit 安装，装好后返回', (tester) async {
      await trigger(tester);
      await tester.tap(find.text('安装服务'));
      await tester.pumpAndSettle();
      expect(spyCubit.installCalls, 1);
      expect(find.byKey(const ValueKey('service-install-panel')), findsNothing);
      expect(returned, isTrue);
    });
  });

  testWidgets('stopped 且确认启动：对话框进入等待态，完成后关闭并刷新', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.stopped;
    fakeSingBox.startGate = Completer<void>();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsOneWidget);
    expect(DesktopDialogRoute.open.value, 1, reason: '顶条看这个数跟着压暗');
    await tester.tap(find.byKey(ok));
    await tester.pump();
    // 启动进行中：对话框保持打开、进入等待态（按钮消失）
    expect(fakeSingBox.startCalls, 1);
    expect(find.byKey(panel), findsOneWidget);
    expect(find.byKey(ok), findsNothing);
    expect(find.byKey(cancel), findsNothing);
    // 启动完成：对话框关闭、刷新服务状态
    fakeSingBox.startGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(spyCubit.refreshCalls, 1);
  });

  testWidgets('点「启动服务」以后按钮收起、换成「正在启动」：这一行读屏会播报（状态变了）', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.stopped;
    fakeSingBox.startGate = Completer<void>();
    final handle = tester.ensureSemantics();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ok));
    await tester.pump();
    final starting = S.of(tester.element(find.byKey(panel))).serviceRestoreStarting;
    expect(
      find.semantics.byPredicate((n) => n.flagsCollection.isLiveRegion && n.label.contains(starting)),
      findsOneWidget,
    );
    // 不放转圈：没有显卡时它占满处理器，启动反而慢下来
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    fakeSingBox.startGate!.complete();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  test('等待时说的是接下来要做什么，不只是「请稍候」', () {
    expect(lookupS(const Locale('zh')).serviceRestoreStarting, '接下来会弹出管理员权限确认，同意后启动服务。');
    expect(
      lookupS(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')).serviceRestoreStarting,
      '接下來會跳出管理員權限確認，同意後啟動服務。',
    );
    expect(
      lookupS(const Locale('en')).serviceRestoreStarting,
      'An administrator permission prompt will appear. Approve it to start the service.',
    );
  });

  testWidgets('启动等待期间点击对话框外部不会误关', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.stopped;
    fakeSingBox.startGate = Completer<void>();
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
    fakeSingBox.startGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
  });

  testWidgets('stopped 但点取消：关框、不启动、不刷新，连接放行', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.stopped;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(cancel));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(fakeSingBox.startCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('startService 失败（UAC 被拒/超时）：不抛异常、仍关闭并刷新', (tester) async {
    fakeSingBox.status = WindowsServiceStatus.stopped;
    fakeSingBox.startResult = false;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ok));
    await tester.pumpAndSettle();
    expect(fakeSingBox.startCalls, 1);
    expect(find.byKey(panel), findsNothing);
    expect(spyCubit.refreshCalls, 1);
  });

  testWidgets('状态查询抛异常：不弹框、不启动，静默放行', (tester) async {
    fakeSingBox.statusError = StateError('status CLI 子进程失败');
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsNothing);
    expect(fakeSingBox.startCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('检测期间调用点被移除：对话框仍经 root navigator 弹出（真机回归）', (tester) async {
    // 真机 bug 预防：queryServiceStatus 的异步间隙（status CLI 子进程）里调用点
    // element 失活，showDialog 用其 context 时 Localizations 查找失效而炸；
    // 对话框必须改用 root navigator 的 context（不依赖调用点存活）
    fakeSingBox.status = WindowsServiceStatus.stopped;
    fakeSingBox.statusGate = Completer<void>();
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pump(); // gate 进入 await queryServiceStatus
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
    fakeSingBox.statusGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(panel), findsOneWidget);
    await tester.tap(find.byKey(ok));
    await tester.pumpAndSettle();
    expect(fakeSingBox.startCalls, 1);
  });
}
