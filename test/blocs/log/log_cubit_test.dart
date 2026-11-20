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

  test('一批日志只发一次状态（不是每行一次）', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    final states = <LogState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);

    fake.logController.add([for (var i = 0; i < 50; i++) ClientLog(level: 4, message: 'INFO line $i')]);
    await pumpEventQueue();

    expect(states, hasLength(1));
    expect(cubit.state.logs, hasLength(50));
    expect(cubit.state.logs.last.log, contains('line 49'));
  });

  test('日志有上限：超过以后丢最旧的，最新的留着', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();

    const total = LogCubit.maxLogs + 120;
    for (var start = 0; start < total; start += 400) {
      fake.logController.add([
        for (var i = start; i < start + 400 && i < total; i++) ClientLog(level: 4, message: 'INFO line $i'),
      ]);
    }
    await pumpEventQueue();

    expect(cubit.state.logs, hasLength(LogCubit.maxLogs));
    expect(cubit.state.logs.first.log, contains('line 120'));
    expect(cubit.state.logs.last.log, contains('line ${total - 1}'));
  });

  test('被级别筛掉的行不进列表；整批都被筛掉时不发状态', () async {
    SettingsStorage().logLevel = LogLevel.warn;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    final states = <LogState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);

    fake.logController.add([const ClientLog(level: 4, message: 'INFO quiet')]);
    await pumpEventQueue();
    expect(states, isEmpty);

    fake.logController.add([
      const ClientLog(level: 4, message: 'INFO quiet'),
      const ClientLog(level: 2, message: 'ERROR loud'),
    ]);
    await pumpEventQueue();
    expect(cubit.state.logs.map((l) => l.level), [LogLevel.error]);
  });
}
