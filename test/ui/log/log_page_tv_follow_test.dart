import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/recording_vpn_bloc.dart';
import '../../helpers/tv_mode_helper.dart';

/// 电视日志页跟不跟着新日志往下滚：停在最底下时跟随；拿着焦点往回翻了的，不拽它。
void main() {
  setUp(SettingsStorage.mockInit);

  final list = find.byKey(const ValueKey('tv-log-list'));

  ScrollPosition position(WidgetTester tester) =>
      tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;

  Future<void> frames(WidgetTester tester, [int count = 8]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// 一行日志；[folds] 越大折的行越多
  SingBoxLog line(String name, {int folds = 0}) =>
      SingBoxLog(log: '$name${' 到 node-a 的连接已经建立' * (1 + folds * 8)}', level: LogLevel.info);

  Future<_LogCubit> pumpLog(WidgetTester tester, {int count = 60}) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpn = RecordingVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
    addTearDown(vpn.close);
    sl.registerSingleton<VpnBloc>(vpn);
    addTearDown(() => sl.unregister<VpnBloc>());
    final log = _LogCubit();
    addTearDown(log.close);

    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          home: LogPage(cubit: log),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await frames(tester, 2);
    if (count > 0) {
      log.push([for (var i = 0; i < count; i++) line('第 $i 行', folds: i % 4)]);
      await frames(tester);
    }
    return log;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
  }

  /// 从页头进到日志列表里
  Future<void> enterList(WidgetTester tester) async {
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tv-log-list');
  }

  void expectAtEnd(WidgetTester tester, String name, String reason) {
    expect(position(tester).pixels, moreOrLessEquals(position(tester).maxScrollExtent, epsilon: 1), reason: reason);
    final last = find.textContaining(name, findRichText: true);
    expect(last, findsOneWidget, reason: reason);
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(tester.getRect(list).bottom), reason: reason);
  }

  /// 长短不一的几批：先短后长、先长后短、很多行、一行特别长
  final batches = <List<SingBoxLog>>[
    [line('甲一'), line('甲末')],
    [line('乙一'), line('乙二', folds: 3), line('乙末', folds: 6)],
    [line('丙一', folds: 9), line('丙末')],
    [for (var i = 0; i < 40; i++) line('丁 $i', folds: i < 20 ? 0 : 5), line('丁末')],
    [line('戊末', folds: 12)],
    [for (var i = 0; i < 80; i++) line('己 $i', folds: i.isEven ? 0 : 7), line('己末', folds: 2)],
  ];
  const ends = ['甲末', '乙末', '丙末', '丁末', '戊末', '己末'];

  testWidgets('拿着焦点停在最底下：连着来几批长短不一的日志，每次都跟到最底下', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    for (final (i, batch) in batches.indexed) {
      log.push(batch);
      await frames(tester);
      expectAtEnd(tester, ends[i], '拿着焦点在最底下，第 ${i + 1} 批以后没有跟到最底下');
    }
  });

  testWidgets('拿着焦点停在最底下：日志一帧一批地来，停下来以后在最底下', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    for (final batch in batches) {
      log.push(batch);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await frames(tester);
    expectAtEnd(tester, '己末', '日志接连到来时跟随断了');
  });

  testWidgets('没拿着焦点：照旧跟随', (tester) async {
    final log = await pumpLog(tester);
    for (final (i, batch) in batches.indexed) {
      log.push(batch);
      await frames(tester);
      expectAtEnd(tester, ends[i], '没拿着焦点，第 ${i + 1} 批以后没有跟到最底下');
    }
  });

  for (final focused in [true, false]) {
    final how = focused ? '拿着焦点停在最底下' : '没拿着焦点';
    testWidgets('日志已经收满、来一行丢一行，条数不再变：$how，照样跟到最底下', (tester) async {
      final log = await pumpLog(tester, count: LogCubit.maxLogs);
      if (focused) await enterList(tester);
      for (var i = 0; i < 4; i++) {
        final name = '满后第 $i 行';
        log.addLocal(line(name, folds: 6 + i * 3).log);
        await frames(tester);
        expect(log.state.logs, hasLength(LogCubit.maxLogs), reason: '前提：条数停在上限');
        expectAtEnd(tester, name, '日志收满以后，$how，$name没有跟到最底下');
      }
    });
  }

  testWidgets('日志已经收满：拿着焦点往回翻，新日志不拽它', (tester) async {
    final log = await pumpLog(tester, count: LogCubit.maxLogs);
    await enterList(tester);
    await press(tester, LogicalKeyboardKey.arrowUp, 4);
    final at = position(tester).pixels;
    expect(at, lessThan(position(tester).maxScrollExtent - 100), reason: '前提：不在最底下');
    log.addLocal(line('满后来的', folds: 6).log);
    await frames(tester);
    expect(log.state.logs, hasLength(LogCubit.maxLogs), reason: '前提：条数停在上限');
    expect(position(tester).pixels, at, reason: '在往回看，被新日志拽走了');
  });

  testWidgets('拿着焦点往回翻：新日志不拽它；再翻到最底下，又跟随', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    await press(tester, LogicalKeyboardKey.arrowUp, 4);
    final at = position(tester).pixels;
    expect(at, lessThan(position(tester).maxScrollExtent - 100));
    for (final batch in batches.take(3)) {
      log.push(batch);
      await frames(tester);
      expect(position(tester).pixels, at, reason: '在往回看，被新日志拽走了');
    }

    for (var i = 0; i < 200 && position(tester).pixels < position(tester).maxScrollExtent; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    for (final (i, batch) in batches.indexed.skip(3)) {
      log.push(batch);
      await frames(tester);
      expectAtEnd(tester, ends[i], '翻回最底下以后，第 ${i + 1} 批没有跟到最底下');
    }
  });

  testWidgets('新日志刚到、还在往下跟的时候按 ↑：停在翻到的地方', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    log.push(batches[5]);
    await tester.pump();
    await press(tester, LogicalKeyboardKey.arrowUp);
    final at = position(tester).pixels;
    await frames(tester);
    expect(position(tester).pixels, at);
    expect(at, lessThan(position(tester).maxScrollExtent - 1));
  });

  testWidgets('拿着焦点往回翻以后，窗口变高、列表正好落到最底下：按 ↓ 以后又跟随', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    await press(tester, LogicalKeyboardKey.arrowUp);
    tester.view.physicalSize = const Size(960, 900);
    await frames(tester, 2);
    expect(position(tester).pixels, position(tester).maxScrollExtent);
    await press(tester, LogicalKeyboardKey.arrowDown);
    log.push(batches[1]);
    await frames(tester);
    expectAtEnd(tester, '乙末', '翻到最底下以后没有跟随');
  });

  testWidgets('换筛选、暂停这些和新日志无关的重建：不动滚动位置', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    await press(tester, LogicalKeyboardKey.arrowUp, 3);
    final at = position(tester).pixels;
    log.onFilterChanged(LogLevel.trace, false);
    await frames(tester);
    log.pauseListening();
    await frames(tester);
    expect(position(tester).pixels, at);
    // 回到页头也不动
    await press(tester, LogicalKeyboardKey.arrowLeft);
    log.onFilterChanged(LogLevel.trace, true);
    await frames(tester);
    expect(position(tester).pixels, at);
  });

  testWidgets('往回翻以后清空：再来新日志照常跟随，拿着焦点也跟', (tester) async {
    final log = await pumpLog(tester);
    await enterList(tester);
    await press(tester, LogicalKeyboardKey.arrowUp, 3);
    log.clearLogs();
    await frames(tester);
    expect(list, findsNothing);
    log.push([line('新的一行')]);
    await frames(tester);
    Focus.of(tester.element(find.descendant(of: list, matching: find.byType(Scrollable)))).requestFocus();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tv-log-list');
    for (final (i, batch) in batches.indexed) {
      log.push(batch);
      await frames(tester);
      expectAtEnd(tester, ends[i], '清空以后，第 ${i + 1} 批没有跟到最底下');
    }
  });
}

/// 日志由测试直接推，不订阅内核的日志流
class _LogCubit extends LogCubit {
  _LogCubit() : super(singBox: NoopFlutterSingBox());

  void push(List<SingBoxLog> added) => emit(state.copyWith(logs: [...state.logs, ...added]));
}
