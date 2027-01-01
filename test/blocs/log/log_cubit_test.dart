import 'dart:async';

import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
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

  test('常驻的那一份有上限：超过以后丢最旧的，最新的留着', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake, resident: true);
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

  test('每一行带着收到它的时间', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final at = DateTime(2000, 1, 2, 3, 4, 5);
    final cubit = LogCubit(singBox: fake, now: () => at);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([const ClientLog(level: 4, message: 'INFO hello')]);
    await pumpEventQueue();
    expect(cubit.state.logs.single.time, at);
  });

  test('常驻的那一份（桌面）：暂停期间来的日志直接丢掉，不在后台攒着；继续以后只收新的', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake, resident: true);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    cubit.pauseListening();
    fake.logController.add([for (var i = 0; i < 100; i++) ClientLog(level: 4, message: 'INFO paused $i')]);
    await pumpEventQueue();
    expect(cubit.state.logs, isEmpty);

    cubit.beginListening();
    await pumpEventQueue();
    expect(cubit.state.logs, isEmpty, reason: '暂停期间的不补回来');
    fake.logController.add([const ClientLog(level: 4, message: 'INFO after')]);
    await pumpEventQueue();
    expect(cubit.state.logs.single.log, contains('after'));
  });

  test('关掉一个级别：已经在列表里的这一级的行不显示；再打开，这些行回来', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 4, message: 'INFO a'),
      const ClientLog(level: 2, message: 'ERROR b'),
      const ClientLog(level: 4, message: 'INFO c'),
    ]);
    await pumpEventQueue();
    cubit.onFilterChanged(LogLevel.info, false);
    expect(cubit.visibleLogs.map((l) => l.log), ['ERROR b']);
    expect(cubit.state.logs, hasLength(3), reason: '只是不显示，不删');
    cubit.onFilterChanged(LogLevel.info, true);
    expect(cubit.visibleLogs.map((l) => l.log), ['INFO a', 'ERROR b', 'INFO c']);
  });

  test('关掉的级别：之后来的这一级的行照旧不收', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    cubit.onFilterChanged(LogLevel.info, false);
    fake.logController.add([const ClientLog(level: 4, message: 'INFO later')]);
    await pumpEventQueue();
    cubit.onFilterChanged(LogLevel.info, true);
    expect(cubit.state.logs, isEmpty);
  });

  test('在设置里改了日志级别：重算以后新级别的行收得到，原来关掉的级别仍然关着', () async {
    SettingsStorage().logLevel = LogLevel.warn;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    cubit.onFilterChanged(LogLevel.error, false);
    expect(cubit.state.levelFilters.keys, isNot(contains(LogLevel.debug)));

    SettingsStorage().logLevel = LogLevel.debug;
    cubit.refreshLevels();
    expect(cubit.state.levelFilters[LogLevel.debug], isTrue);
    expect(cubit.state.levelFilters[LogLevel.error], isFalse, reason: '用户关掉的保留');

    fake.logController.add([const ClientLog(level: 5, message: 'DEBUG detail')]);
    await pumpEventQueue();
    expect(cubit.state.logs.single.level, LogLevel.debug);
  });

  test('关掉一个级别后在设置里提高日志级别：这一级收下的行仍不显示，筛选里还能重新打开', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake, resident: true);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 4, message: 'INFO connection opened'),
      const ClientLog(level: 2, message: 'ERROR start service failed'),
    ]);
    await pumpEventQueue();
    cubit.onFilterChanged(LogLevel.info, false);

    SettingsStorage().logLevel = LogLevel.warn;
    cubit.refreshLevels();
    expect(cubit.visibleLogs.map((l) => l.log), ['ERROR start service failed']);
    expect(cubit.state.logs, hasLength(2));
    expect(cubit.state.levelFilters[LogLevel.info], isFalse, reason: '用户关掉的级别留在筛选里，才能重新打开');
    expect(
      cubit.state.levelFilters.keys.toList(),
      [LogLevel.info, LogLevel.warn, LogLevel.error, LogLevel.fatal, LogLevel.panic],
      reason: '按级别的顺序排',
    );

    cubit.onFilterChanged(LogLevel.info, true);
    expect(cubit.visibleLogs.map((l) => l.log), ['INFO connection opened', 'ERROR start service failed']);
  });

  test('没关的级别在设置里提高日志级别以后从筛选里拿掉，它收下的行照旧显示', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake, resident: true);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 4, message: 'INFO connection opened'),
      const ClientLog(level: 2, message: 'ERROR start service failed'),
    ]);
    await pumpEventQueue();

    SettingsStorage().logLevel = LogLevel.warn;
    cubit.refreshLevels();
    expect(cubit.state.levelFilters.keys, isNot(contains(LogLevel.info)));
    expect(cubit.visibleLogs.map((l) => l.log), ['INFO connection opened', 'ERROR start service failed']);
  });

  test('应用自己加的一行（连接失败的原因）：不受级别筛选和暂停影响', () {
    SettingsStorage().logLevel = LogLevel.fatal;
    final cubit = LogCubit(singBox: NoopFlutterSingBox());
    addTearDown(cubit.close);
    cubit.beginListening();
    cubit.pauseListening();
    cubit.addLocal('listen tcp 127.0.0.1:7890: bind: address already in use');
    expect(cubit.state.logs.single.log, contains('address already in use'));
    expect(cubit.state.logs.single.level, LogLevel.error);
    expect(cubit.state.logs.single.time, isNotNull);
  });

  test('关掉一个级别：内核的这一级的行不显示，应用自己加的那一行（连接失败的原因）照样显示', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    cubit.addLocal('listen tcp 127.0.0.1:7890: bind: address already in use');
    fake.logController.add([const ClientLog(level: 2, message: 'ERROR start service failed')]);
    await pumpEventQueue();
    expect(cubit.state.logs, hasLength(2));
    cubit.onFilterChanged(LogLevel.error, false);
    expect(cubit.visibleLogs.map((l) => l.log), ['listen tcp 127.0.0.1:7890: bind: address already in use']);
  });

  test('暂停期间来的日志直接丢掉：手机、平板、TV 和桌面一样，继续以后只收新的', () async {
    SettingsStorage().logLevel = LogLevel.info;
    for (final resident in [false, true]) {
      // 不用广播流：订阅停着的时候它会攒，攒了就会在继续以后补回来
      final controller = StreamController<List<ClientLog>>();
      final cubit = LogCubit(singBox: _SingleSingBox(controller.stream), resident: resident);
      cubit.beginListening();
      cubit.pauseListening();
      controller.add([const ClientLog(level: 4, message: 'INFO while paused')]);
      await pumpEventQueue();
      cubit.beginListening();
      controller.add([const ClientLog(level: 4, message: 'INFO after')]);
      await pumpEventQueue();
      expect(cubit.state.logs.single.log, contains('after'), reason: 'resident=$resident');
      await cubit.close();
      await controller.close();
    }
  });

  test('最多留 5000 行，丢最旧的：手机、平板、TV 和桌面一样', () async {
    SettingsStorage().logLevel = LogLevel.info;
    for (final resident in [false, true]) {
      final fake = _FakeSingBox();
      final cubit = LogCubit(singBox: fake, resident: resident);
      cubit.beginListening();
      fake.logController.add([for (var i = 0; i < LogCubit.maxLogs + 10; i++) ClientLog(level: 4, message: 'INFO $i')]);
      await pumpEventQueue();
      expect(cubit.state.logs, hasLength(LogCubit.maxLogs), reason: 'resident=$resident');
      expect(cubit.state.logs.first.log, contains(' 10'), reason: 'resident=$resident');
      await cubit.close();
      await fake.logController.close();
    }
  });

  test('页面看不见的时候不订阅日志流，收下的行还在；看得见了接着收', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([const ClientLog(level: 4, message: 'INFO one')]);
    await pumpEventQueue();

    cubit.setVisible(false);
    expect(fake.logController.hasListener, isFalse);
    fake.logController.add([const ClientLog(level: 4, message: 'INFO hidden')]);
    await pumpEventQueue();

    cubit.setVisible(true);
    fake.logController.add([const ClientLog(level: 4, message: 'INFO two')]);
    await pumpEventQueue();
    expect(cubit.state.logs, hasLength(2));
    expect(cubit.state.logs.last.log, contains('two'));
  });

  test('用户按过暂停：离开再回来仍然停着', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    cubit.pauseListening();
    cubit.setVisible(false);
    cubit.setVisible(true);
    fake.logController.add([const ClientLog(level: 4, message: 'INFO paused')]);
    await pumpEventQueue();
    expect(cubit.state.logs, isEmpty);
    expect(cubit.state.isListening, isFalse);
  });

  test('一批里有一条级别认不出：它前面的行照样留下', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 4, message: 'INFO kept'),
      const ClientLog(level: 99, message: 'weird'),
    ]);
    await pumpEventQueue();
    expect(cubit.state.logs.map((l) => l.log).join('|'), contains('kept'));
    // 认不出级别的那一条也不丢：当成没有级别的一行
    expect(cubit.state.logs.last.log, 'weird');
    expect(cubit.state.logs.last.level, isNull);
  });

  test('手机上一行日志的内容比级别名还短：不报错，这一批后面的行也照样收', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SettingsStorage().logLevel = LogLevel.info;
    final fake = _FakeSingBox();
    final cubit = LogCubit(singBox: fake, stripLevelPrefix: true);
    addTearDown(cubit.close);
    addTearDown(fake.logController.close);
    cubit.beginListening();
    fake.logController.add([
      const ClientLog(level: 4, message: 'IN'),
      const ClientLog(level: 4, message: 'INFO after'),
    ]);
    await pumpEventQueue();
    expect(cubit.state.logs, hasLength(2));
    expect(cubit.state.logs.last.log, contains('after'));
    expect(cubit.state.logs.last.log, isNot(contains('INFO')), reason: '带级别名前缀的行照样去掉前缀');
    // 没带级别名前缀的行（哪怕和级别名一样长或更长）：一个字都不切
    fake.logController.add([
      const ClientLog(level: 4, message: 'PING'),
      const ClientLog(level: 4, message: 'connection closed'),
      const ClientLog(level: 4, message: 'Information unavailable'),
    ]);
    await pumpEventQueue();
    expect(cubit.state.logs[4].log, 'Information unavailable', reason: '开头只是碰巧和级别名一样的正文不切');
    expect(cubit.state.logs[2].log, 'PING');
    expect(cubit.state.logs[3].log, 'connection closed');
  });

  test('随页面新建的那一份：连按两次暂停，再按一次继续就恢复', () async {
    SettingsStorage().logLevel = LogLevel.info;
    final controller = StreamController<List<ClientLog>>();
    final cubit = LogCubit(singBox: _SingleSingBox(controller.stream));
    addTearDown(cubit.close);
    addTearDown(controller.close);
    cubit.beginListening();
    cubit.pauseListening();
    cubit.pauseListening();
    cubit.beginListening();
    controller.add([const ClientLog(level: 4, message: 'INFO back')]);
    await pumpEventQueue();
    expect(cubit.state.logs.single.log, contains('back'));
  });
}

class _SingleSingBox extends NoopFlutterSingBox {
  _SingleSingBox(this._stream);

  final Stream<List<ClientLog>> _stream;

  @override
  Stream<List<ClientLog>> get logStream => _stream;
}
