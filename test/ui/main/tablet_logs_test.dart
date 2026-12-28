import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import 'shell_rig.dart';

class _LogBox extends NoopFlutterSingBox {
  final lines = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => lines.stream;
}

/// 平板：日志是主框架里的一页，离开以后还留在树里。
void main() {
  late ShellRig rig;
  late _LogBox box;
  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().logLevel = LogLevel.info;
    rig = ShellRig();
    box = _LogBox();
    sl.registerSingleton<VpnBloc>(rig.vpn);
    sl.registerSingleton<FlutterSingBox>(box);
  });
  tearDown(() async {
    await sl.reset(dispose: false);
    await rig.dispose();
    await box.lines.close();
  });

  final viewLogs = find.byKey(const ValueKey('desktop-status-logs'));

  Future<void> go(WidgetTester tester, String page) async {
    await tester.tap(find.text(page).first);
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> line(WidgetTester tester, String text) async {
    box.lines.add([ClientLog(level: 4, message: 'INFO $text')]);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('没连上、又没有收到过日志：侧栏写原因，不放「看日志」', (tester) async {
    await rig.pump(tester, width: 1100);
    rig.vpn.push(const VpnState(failure: VpnErrorKind.permissionDenied));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('desktop-status-failure')), findsOneWidget);
    expect(viewLogs, findsNothing);
    // 电源键失败的提示收尾
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('连着时收过日志，后来断开：「看日志」点进去看得到那几行', (tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
    await rig.pump(tester, width: 1100);
    await go(tester, '日志');
    await line(tester, 'dial node-a');
    expect(find.textContaining('dial node-a'), findsOneWidget);

    rig.vpn.push(const VpnState(failure: VpnErrorKind.permissionDenied));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('dial node-a'), findsOneWidget, reason: '断开以后还在');

    await go(tester, '设置');
    expect(find.textContaining('dial node-a'), findsNothing);
    await tester.tap(viewLogs);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('dial node-a'), findsOneWidget);
  });

  testWidgets('离开日志页就不收，回来接着收', (tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
    await rig.pump(tester, width: 1100);
    expect(box.lines.hasListener, isFalse);
    await go(tester, '日志');
    expect(box.lines.hasListener, isTrue);
    await go(tester, '设置');
    expect(box.lines.hasListener, isFalse);
    await go(tester, '日志');
    expect(box.lines.hasListener, isTrue);
    await line(tester, 'back again');
    expect(find.textContaining('back again'), findsOneWidget);
  });

  testWidgets('先打开日志页，后来才连上：照样收', (tester) async {
    await rig.pump(tester, width: 1100);
    await go(tester, '日志');
    rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
    await tester.pump();
    await line(tester, 'first line');
    rig.vpn.push(const VpnState(failure: VpnErrorKind.permissionDenied));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('first line'), findsOneWidget);
  });

  testWidgets('看过日志以后在设置里放开了更多级别：再进日志页，新级别的行收得到', (tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
    await rig.pump(tester, width: 1100);
    await go(tester, '日志');
    await go(tester, '设置');
    SettingsStorage().logLevel = LogLevel.debug;
    await go(tester, '日志');
    box.lines.add([ClientLog(level: 5, message: 'DEBUG lookup node-a')]);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('lookup node-a'), findsOneWidget);
  });
}
