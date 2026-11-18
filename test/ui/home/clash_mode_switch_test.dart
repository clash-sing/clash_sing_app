import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 首页模式开关测试：
/// 1. 用 Material 的分段按钮呈现，当前模式是选中项（读屏能读出选中状态）；
/// 2. 点另一个模式会下发切换；点当前模式不重复下发。
void main() {
  Future<List<String>> pump(WidgetTester tester, {required String current}) async {
    final calls = <String>[];
    final bloc = _FixedVpnBloc(
      VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(
          modes: [ClashMode.rule, ClashMode.direct, ClashMode.global],
          currentMode: current,
        ),
      ),
      singBox: _RecordingSingBox(calls),
    );
    // 未初始化的 VpnBloc 不下发命令
    bloc.add(const VpnInitRequested());
    addTearDown(bloc.close);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: bloc,
        child: MaterialApp(
          home: const Scaffold(body: ClashModeSwitch()),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('当前模式是分段按钮的选中项', (tester) async {
    await pump(tester, current: ClashMode.rule);

    final segmented = tester.widget<SegmentedButton<String>>(
      find.byType(SegmentedButton<String>),
    );
    expect(segmented.selected, {ClashMode.rule});
    expect(find.text('Rule'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Global'), findsOneWidget);
  });

  testWidgets('点另一个模式下发切换', (tester) async {
    final calls = await pump(tester, current: ClashMode.rule);

    await tester.tap(find.text('Global'));
    await tester.pumpAndSettle();

    expect(calls, ['setClashMode:${ClashMode.global}']);
  });

  testWidgets('点当前模式不重复下发', (tester) async {
    final calls = await pump(tester, current: ClashMode.rule);

    await tester.tap(find.text('Rule'));
    await tester.pumpAndSettle();

    expect(calls, isEmpty);
  });
}

class _RecordingSingBox extends FlutterSingBox {
  _RecordingSingBox(this.calls);

  final List<String> calls;

  @override
  Stream<ProxyState> get proxyStateStream => const Stream.empty();

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();

  @override
  Future<void> setClashMode(String mode) async => calls.add('setClashMode:$mode');
}

/// 固定状态、真实处理命令事件的 VpnBloc 替身。
class _FixedVpnBloc extends VpnBloc {
  _FixedVpnBloc(this._state, {required FlutterSingBox singBox}) : super(singBox: singBox);

  final VpnState _state;

  @override
  VpnState get state => _state;
}
