import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _LogSingBox extends NoopFlutterSingBox {
  final logs = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => logs.stream;
}

class _StartedVpnBloc extends VpnBloc {
  _StartedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 往上翻着看日志时换级别筛选、搜索，和改窗口宽度以后按 Home。
void main() {
  setUp(SettingsStorage.mockInit);
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  final list = find.byKey(const ValueKey('logs-list'));
  late LogCubit cubit;

  Finder row(int i) => find.textContaining('line $i;', findRichText: true);
  double yOf(WidgetTester tester, int i) => tester.getTopLeft(row(i).first).dy;

  Future<ScrollPosition> open(WidgetTester tester, List<ClientLog> rows) async {
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final box = _LogSingBox();
    addTearDown(box.logs.close);
    final vpn = _StartedVpnBloc();
    addTearDown(vpn.close);
    sl.registerSingleton<VpnBloc>(vpn);
    addTearDown(() => sl.unregister<VpnBloc>());
    cubit = LogCubit(singBox: box, resident: true);
    addTearDown(cubit.close);
    cubit.beginListening();
    box.logs.add(rows);
    await tester.pump();
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          locale: const Locale('zh'),
          home: LogPage(cubit: cubit),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final p = tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;
    expect(p.pixels, p.maxScrollExtent);
    return p;
  }

  Future<void> wheel(WidgetTester tester, double dy) async {
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(list), scrollDelta: Offset(0, dy)),
    );
    await tester.pumpAndSettle();
  }

  /// 现在看得见的第一行是第几行。
  int top(WidgetTester tester, int count) {
    final from = tester.getTopLeft(list).dy;
    for (var i = 0; i < count; i++) {
      if (row(i).evaluate().isNotEmpty && tester.getBottomLeft(row(i).first).dy > from) return i;
    }
    throw StateError('没有看得见的行');
  }

  /// 每 [every] 行里有一行是 warn（4 是 info，3 是 warn），其余是 info。[tall]：每一行都折成几行。
  List<ClientLog> rows(int count, {int every = 3, bool tall = false}) => [
    for (var i = 0; i < count; i++)
      ClientLog(level: i % every == 0 ? 3 : 4, message: 'line $i;${tall ? ' long text here' * 24 : ''}'),
  ];

  testWidgets('往上翻着看时关掉一个级别：正在看的那一行留在原处；再打开也一样', (tester) async {
    await open(tester, rows(900));
    await wheel(tester, -6000);
    var at = top(tester, 900);
    while (at % 3 != 0) {
      at++;
    }
    // 看得见的第一行会留下的行：它前面的都不算「正在看的」，先滚到它在最上面
    await wheel(tester, yOf(tester, at) - tester.getTopLeft(list).dy);
    final y = yOf(tester, at);
    cubit.onFilterChanged(LogLevel.info, false);
    await tester.pump();
    expect(yOf(tester, at), closeTo(y, 0.6));
    await tester.pumpAndSettle();
    expect(yOf(tester, at), closeTo(y, 0.6));
    cubit.onFilterChanged(LogLevel.info, true);
    await tester.pumpAndSettle();
    expect(yOf(tester, at), closeTo(y, 0.6));
  }, variant: desktop);

  testWidgets('往上翻着看时搜索：正在看的那一行没有搜到，换成它后面搜到的第一行；清掉搜索不跳', (tester) async {
    await open(tester, rows(3000));
    await wheel(tester, -40000);
    final at = top(tester, 3000);
    final y = yOf(tester, at);
    // 「5;」结尾的：每 10 行一行
    await tester.enterText(find.byType(TextField), '5;');
    await tester.pumpAndSettle();
    final next = at + (5 - at % 10 + 10) % 10;
    expect(yOf(tester, next), closeTo(y, 0.6));
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(yOf(tester, next), closeTo(y, 0.6));
  }, variant: desktop);

  testWidgets('离末尾很近、行又很高时换筛选：正在看的那一行还在原处，最底下不空一块', (tester) async {
    final p = await open(tester, rows(300, every: 2, tall: true));
    await wheel(tester, -2500);
    var at = top(tester, 300);
    if (at.isOdd) at++;
    await wheel(tester, yOf(tester, at) - tester.getTopLeft(list).dy);
    final y = yOf(tester, at);
    cubit.onFilterChanged(LogLevel.info, false);
    await tester.pumpAndSettle();
    expect(yOf(tester, at), closeTo(y, 0.6));
    await wheel(tester, 20000);
    expect(p.pixels, p.maxScrollExtent);
    expect(tester.getBottomLeft(row(298).first).dy, closeTo(tester.getBottomLeft(list).dy - 24, 1));
  }, variant: desktop);

  testWidgets('正在看的往后都被筛掉了：停在最后一行，之后跟着新的走', (tester) async {
    final p = await open(tester, [
      for (var i = 0; i < 600; i++) ClientLog(level: i < 200 ? 3 : 4, message: 'line $i;'),
    ]);
    await wheel(tester, -3000);
    cubit.onFilterChanged(LogLevel.info, false);
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
    expect(row(199), findsOneWidget);
  }, variant: desktop);

  testWidgets('停在最底下时换筛选：照旧在最底下', (tester) async {
    final p = await open(tester, rows(900));
    cubit.onFilterChanged(LogLevel.info, false);
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
    expect(row(897), findsOneWidget);
  }, variant: desktop);

  for (final up in [0.0, 1200.0]) {
    testWidgets('改过窗口宽度、行重新折行以后按 Home：到第一行（${up == 0 ? '停在最底下' : '往上翻过'}）', (tester) async {
      final p = await open(tester, [
        for (var i = 0; i < 900; i++)
          ClientLog(level: 4, message: 'line $i;${i % 7 == 0 ? ' long text here' * 18 : ''}'),
      ]);
      for (var d = 0.0; d < up; d += 100) {
        await wheel(tester, -100);
      }
      tester.view.physicalSize = const Size(560, 700);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(p.pixels, p.minScrollExtent);
      expect(row(0), findsOneWidget);
      await wheel(tester, 100);
      expect(tester.takeException(), isNull);
    }, variant: desktop);
  }
}
