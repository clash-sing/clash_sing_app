import 'dart:async';

import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _FakeSingBox extends NoopFlutterSingBox {
  final logController = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => logController.stream;
}

void main() {
  setUp(SettingsStorage.mockInit);

  test('初始状态按日志级别过滤生成过滤器', () {
    SettingsStorage().logLevel = LogLevel.info;
    final cubit = LogCubit(singBox: NoopFlutterSingBox());
    addTearDown(cubit.close);

    expect(cubit.state.isListening, isFalse);
    expect(cubit.state.levelFilters.keys, isNot(contains(LogLevel.debug)));
    expect(cubit.state.levelFilters[LogLevel.info], isTrue);
  });

  test('beginListening 接收日志并按过滤级别写入', () async {
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);

    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 1, message: 'WARN hello'),
    ]);
    await pumpEventQueue();

    expect(cubit.state.isListening, isTrue);
    expect(cubit.state.logs, isNotEmpty);
  });

  test('pauseListening 后暂停接收，clearLogs 清空', () {
    final cubit = LogCubit(singBox: NoopFlutterSingBox());
    addTearDown(cubit.close);

    cubit.beginListening();
    cubit.pauseListening();
    cubit.clearLogs();

    expect(cubit.state.isListening, isFalse);
    expect(cubit.state.logs, isEmpty);
  });
}
