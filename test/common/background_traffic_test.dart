import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/background_traffic.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_flutter_sing_box.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(WidgetsBinding.instance.resetInternalState);
  tearDown(WidgetsBinding.instance.resetInternalState);

  late FakeFlutterSingBox fake;

  bool receiving() => fake.clientStatusController.hasListener;

  /// 像系统那样通知一次前后台变化。
  Future<void> lifecycle(AppLifecycleState state) async {
    WidgetsBinding.instance.handleAppLifecycleStateChanged(state);
    await pumpEventQueue();
  }

  Future<void> start() async {
    fake = FakeFlutterSingBox();
    addTearDown(fake.dispose);
    final bloc = VpnBloc(singBox: fake)..add(const VpnInitRequested());
    addTearDown(bloc.close);
    final traffic = BackgroundTraffic(bloc)..start();
    addTearDown(() => WidgetsBinding.instance.removeObserver(traffic));
    await pumpEventQueue();
  }

  test('进后台不收流量，回到前台接着收', () async {
    await start();
    expect(receiving(), isTrue);
    await lifecycle(AppLifecycleState.paused);
    expect(receiving(), isFalse);
    await lifecycle(AppLifecycleState.resumed);
    expect(receiving(), isTrue);
  });

  test('失去焦点（下拉通知栏、系统对话框）时界面还看得见：照收', () async {
    await start();
    await lifecycle(AppLifecycleState.inactive);
    expect(receiving(), isTrue);
  });

  test('分屏时从后台重新显示，焦点在另一个窗口：接着收', () async {
    await start();
    await lifecycle(AppLifecycleState.paused);
    await lifecycle(AppLifecycleState.inactive);
    expect(receiving(), isTrue);
  });

  test('启动时已经在后台：不收，回到前台才收', () async {
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await start();
    expect(receiving(), isFalse);
    await lifecycle(AppLifecycleState.resumed);
    expect(receiving(), isTrue);
  });
}
