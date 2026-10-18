import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/vpn_error_listener.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_flutter_sing_box.dart';

/// VpnErrorListener 的监听语义：
/// 1. 异常停止且 errMessage 非空 → 弹原始错误文案；
/// 2. 正常停止（errMessage 为 null）→ 不弹；
/// 3. 监听器挂载前已存在的错误 → 不补弹（BlocListener 不重放当前状态）。
void main() {
  late FakeFlutterSingBox fake;
  late VpnBloc bloc;

  setUp(() {
    fake = FakeFlutterSingBox();
    bloc = VpnBloc(singBox: fake);
    addTearDown(() async {
      await bloc.close();
      await fake.dispose();
    });
  });

  Future<void> initBloc(WidgetTester tester) async {
    bloc.add(const VpnInitRequested());
    // testWidgets 运行在 fake async 区，用 runAsync 让 bloc 事件真正被处理
    await tester.runAsync(() => pumpEventQueue());
  }

  Future<void> pumpListener(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: VpnErrorListener(
          child: MaterialApp(
            // 与生产一致：SnackBarUtil 通过全局 key 找 ScaffoldMessenger
            scaffoldMessengerKey: scaffoldMessengerKey,
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('异常停止弹出原始错误文案', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    expect(bloc.state.proxyState, isA<ProxyStarted>());

    fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('内核启动失败'), findsOneWidget);
  });

  testWidgets('正常停止不弹出提示', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();

    fake.proxyStateController.add(const ProxyStopped());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(bloc.state.proxyState, isA<ProxyStopped>());
    expect(bloc.state.error, isNull);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('挂载前已存在的错误不补弹', (tester) async {
    await initBloc(tester);
    fake.proxyStateController.add(const ProxyStopped(errMessage: '上次启动失败'));
    await tester.runAsync(() => pumpEventQueue());
    expect(bloc.state.error, '上次启动失败');

    await pumpListener(tester);

    expect(find.byType(SnackBar), findsNothing);
  });
}
