import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/home/helper_update_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 可控的插件 facade fake：只覆写 helper 更新门需要的两个方法。
class FakeSingBox extends FlutterSingBox {
  FakeSingBox({this.pending = false, this.restartResult = true});

  /// hasPendingHelperUpdate 的返回值。
  bool pending;
  /// restartService 的返回值。
  bool restartResult;
  /// restartService 被调用次数。
  int restartCalls = 0;

  @override
  Future<bool> hasPendingHelperUpdate() async => pending;

  @override
  Future<bool> restartService() async {
    restartCalls += 1;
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

void main() {
  late FakeSingBox fakeSingBox;
  late SpyServiceCubit spyCubit;

  setUp(() async {
    // get_it 的 reset() 返回 Future：不 await 的话清理动作会排程到注册之后
    // 执行，把刚注册的 fake 清掉（曾导致 gate 静默失败、用例假通过/假失败）
    await sl.reset();
    fakeSingBox = FakeSingBox();
    sl.registerSingleton<FlutterSingBox>(fakeSingBox);
    // WindowsServiceCubit 构造内部即 refresh 一次，构造后清零再交给测试断言
    spyCubit = SpyServiceCubit()..refreshCalls = 0;
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<WindowsServiceCubit>.value(
        value: spyCubit,
        child: MaterialApp(
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => FilledButton(
                  onPressed: () => ensureHelperUpdated(context),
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
    expect(find.byType(AlertDialog), findsNothing);
    expect(fakeSingBox.restartCalls, 0);
    expect(spyCubit.refreshCalls, 0);
  });

  testWidgets('命中且确认重启：调 restartService 并刷新服务状态', (tester) async {
    fakeSingBox.pending = true;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    // 对话框 actions：TextButton=本次跳过、FilledButton=立即重启（类型定位，
    // 避免依赖具体 locale 文案）
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(fakeSingBox.restartCalls, 1);
    expect(spyCubit.refreshCalls, 1);
  });

  testWidgets('命中但点跳过：不重启、不刷新，连接放行', (tester) async {
    fakeSingBox.pending = true;
    await pumpHost(tester);
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextButton).first);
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
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(fakeSingBox.restartCalls, 1);
    expect(spyCubit.refreshCalls, 1);
  });
}
