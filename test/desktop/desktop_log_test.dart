import 'dart:async';

import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/noop_flutter_sing_box.dart';

class _FakeSingBox extends NoopFlutterSingBox {
  final logController = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => logController.stream;
}

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

/// 桌面上的日志：开始连接就收（第一次连接就失败也看得到），断开以后留着；
/// 连接失败的原因留下来，并写进日志。
void main() {
  late _FakeSingBox singBox;
  late LogCubit cubit;
  late _FakeVpnBloc vpn;

  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().logLevel = LogLevel.info;
    singBox = _FakeSingBox();
    cubit = LogCubit(singBox: singBox);
    DesktopLog.cubit = cubit;
    DesktopLog.failureReason.value = null;
    vpn = _FakeVpnBloc();
  });

  tearDown(() async {
    await vpn.close();
    await cubit.close();
    await singBox.logController.close();
    DesktopLog.cubit = null;
    DesktopLog.failureReason.value = null;
  });

  Future<void> pump(WidgetTester tester, {bool enabled = true}) async {
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: DesktopLogBinding(enabled: enabled, child: const SizedBox()),
      ),
    );
    await tester.pump();
  }

  Future<void> push(WidgetTester tester, VpnState state) async {
    vpn.push(state);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('第一次连接就失败（从没连上过）：连接途中的日志和失败原因都在', (tester) async {
    await pump(tester);
    expect(cubit.state.isListening, isFalse);

    await push(tester, const VpnState(proxyState: ProxyStarting()));
    expect(cubit.state.isListening, isTrue, reason: '开始连接就收，不等连上');
    singBox.logController.add([const ClientLog(level: 4, message: 'INFO starting inbound')]);
    await tester.pump();

    await push(
      tester,
      VpnState(
        error: Exception('listen tcp 127.0.0.1:7890: bind: address already in use'),
        errorIsFailure: true,
        failure: VpnErrorKind.other,
      ),
    );
    expect(DesktopLog.failureReason.value, contains('address already in use'));
    expect(cubit.state.logs.map((l) => l.log).join('\n'), contains('starting inbound'));
    expect(cubit.state.logs.last.log, contains('address already in use'));
    expect(cubit.state.logs.last.level, LogLevel.error);
  });

  testWidgets('断开以后日志留着；失败的记录清掉时（重新开始连接）原因也清掉', (tester) async {
    await pump(tester);
    await push(tester, const VpnState(proxyState: ProxyStarting()));
    await push(
      tester,
      VpnState(error: Exception('boom'), errorIsFailure: true, failure: VpnErrorKind.other),
    );
    expect(DesktopLog.failureReason.value, isNotNull);
    final kept = cubit.state.logs.length;
    expect(kept, greaterThan(0));

    await push(tester, const VpnState(proxyState: ProxyStarting()));
    expect(DesktopLog.failureReason.value, isNull);
    expect(cubit.state.logs.length, kept, reason: '上一次的日志不清');
  });

  testWidgets('别的命令出的错（不是连接失败本身）：不记成失败原因', (tester) async {
    await pump(tester);
    await push(tester, const VpnState(proxyState: ProxyStarted()));
    await push(tester, VpnState(proxyState: const ProxyStarted(), error: Exception('select outbound failed')));
    expect(DesktopLog.failureReason.value, isNull);
  });

  testWidgets('每次开始连接按现在的设置重算日志级别', (tester) async {
    SettingsStorage().logLevel = LogLevel.warn;
    await cubit.close();
    cubit = LogCubit(singBox: singBox);
    DesktopLog.cubit = cubit;
    await pump(tester);
    expect(cubit.state.levelFilters.keys, isNot(contains(LogLevel.debug)));
    SettingsStorage().logLevel = LogLevel.debug;
    await push(tester, const VpnState(proxyState: ProxyStarting()));
    expect(cubit.state.levelFilters[LogLevel.debug], isTrue);
  });

  testWidgets('不是桌面平台：什么都不做', (tester) async {
    await pump(tester, enabled: false);
    await push(tester, const VpnState(proxyState: ProxyStarting()));
    expect(cubit.state.isListening, isFalse);
  });
}
