import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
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

/// 往上翻着看日志时，新来的行不打扰：不拉回底部，正在看的那一行不动。
void main() {
  setUp(SettingsStorage.mockInit);
  final all = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android});
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  late _LogSingBox box;
  late int n;
  final list = find.byKey(const ValueKey('logs-list'));

  /// 来 [count] 行，和 Windows 上的内核一样一行一次。
  void push(int count) {
    for (var i = 0; i < count; i++) {
      box.logs.add([ClientLog(level: 4, message: 'line ${n++};')]);
    }
  }

  /// 页面是不是看得见（桌面上去了别的页时，日志页留在树里、动画停着）。
  late ValueNotifier<bool> shown;

  Future<ScrollPosition> open(WidgetTester tester, int rows) async {
    n = 0;
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    box = _LogSingBox();
    addTearDown(box.logs.close);
    final vpn = _StartedVpnBloc();
    addTearDown(vpn.close);
    sl.registerSingleton<VpnBloc>(vpn);
    addTearDown(() => sl.unregister<VpnBloc>());
    final cubit = LogCubit(singBox: box, resident: true);
    addTearDown(cubit.close);
    cubit.beginListening();
    shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    box.logs.add([for (var i = 0; i < rows; i++) ClientLog(level: 4, message: 'line ${n++};')]);
    await tester.pump();
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          locale: const Locale('zh'),
          home: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, on, child) => TickerMode(enabled: on, child: child!),
            child: LogPage(cubit: cubit),
          ),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final p = tester.state<ScrollableState>(find.byType(Scrollable).last).position;
    expect(p.pixels, p.maxScrollExtent);
    return p;
  }

  /// 第 [i] 行画在多高的地方；没有画出来是 null。
  double? yOf(WidgetTester tester, int i) {
    final row = find.textContaining('line $i;', findRichText: true);
    return row.evaluate().isEmpty ? null : tester.getTopLeft(row.first).dy;
  }

  for (final kind in [PointerDeviceKind.trackpad, PointerDeviceKind.touch]) {
    testWidgets('${kind.name}：停在最底下，慢慢往上推时来了新日志，推了多少就走多少', (tester) async {
      final p = await open(tester, 500);
      final bottom = p.pixels;
      final at = tester.getCenter(list);
      final g = await tester.createGesture(kind: kind);
      if (kind == PointerDeviceKind.trackpad) {
        await g.panZoomStart(at);
      } else {
        await g.down(at);
        // 手指要先走过一段才算拖动
        await g.moveBy(const Offset(0, 20));
        await tester.pump();
      }
      final from = p.pixels;
      for (var i = 1; i <= 30; i++) {
        kind == PointerDeviceKind.trackpad
            ? await g.panZoomUpdate(at, pan: Offset(0, i * 3))
            : await g.moveBy(const Offset(0, 3));
        if (i % 5 == 0) push(1);
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(from - p.pixels, closeTo(90, 1));
      kind == PointerDeviceKind.trackpad ? await g.panZoomEnd() : await g.up();
      await tester.pumpAndSettle();
      expect(p.pixels, lessThan(bottom - 60), reason: '松手以后也不拉回去');
    }, variant: all);
  }

  testWidgets('只往上滚了一点点也算在看：新日志不把它拉回去；滚回最底下接着跟', (tester) async {
    final p = await open(tester, 500);
    Future<void> wheel(double dy) async {
      await tester.sendEventToBinding(PointerScrollEvent(position: tester.getCenter(list), scrollDelta: Offset(0, dy)));
      await tester.pumpAndSettle();
    }

    await wheel(-10);
    final at = p.pixels;
    push(3);
    await tester.pumpAndSettle();
    expect(p.pixels, at);
    await wheel(2000);
    push(3);
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
    expect(yOf(tester, n - 1), isNotNull);
  }, variant: desktop);

  testWidgets('收满以后往上翻着看：来新行时正在看的行不动；回到最底下看得到最新的一行', (tester) async {
    final p = await open(tester, LogCubit.maxLogs);
    p.jumpTo(p.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    final rows = find.textContaining(RegExp(r'line \d+;'), findRichText: true);
    final middle = tester.widgetList<RichText>(rows).elementAt(rows.evaluate().length ~/ 2);
    final row = int.parse(RegExp(r'line (\d+);').firstMatch(middle.text.toPlainText())![1]!);
    final y = yOf(tester, row);
    for (var i = 0; i < 20; i++) {
      push(3);
      await tester.pump();
      await tester.pump();
      expect(yOf(tester, row), y);
    }
    p.jumpTo(p.maxScrollExtent);
    push(1);
    await tester.pumpAndSettle();
    expect(yOf(tester, n - 1), isNotNull);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('看不见的时候不跟着每一行重建；回来时是最新的', (tester) async {
    final p = await open(tester, 200);
    shown.value = false;
    await tester.pump();
    push(5);
    await tester.pump();
    await tester.pump();
    expect(yOf(tester, n - 1), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
    shown.value = true;
    await tester.pumpAndSettle();
    expect(yOf(tester, n - 1), isNotNull);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  group('选着文字', () {
    /// 现在看得见的中间那一行是第几行。
    int middleRow(WidgetTester tester) {
      final rows = find.textContaining(RegExp(r'line \d+;'), findRichText: true);
      final middle = tester.widgetList<RichText>(rows).elementAt(rows.evaluate().length ~/ 2);
      return int.parse(RegExp(r'line (\d+);').firstMatch(middle.text.toPlainText())![1]!);
    }

    /// 用鼠标在第 [row] 行上拖出一段选区。
    Future<void> select(WidgetTester tester, int row) async {
      final at = tester.getRect(find.textContaining('line $row;', findRichText: true).first);
      final g = await tester.startGesture(at.centerLeft + const Offset(4, 0), kind: PointerDeviceKind.mouse);
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await g.up();
      await tester.pumpAndSettle();
    }

    /// 点一下列表里的空处：取消选区。
    Future<void> clear(WidgetTester tester) async {
      // 离上一次点得够久，不算成双击
      await tester.pump(const Duration(seconds: 1));
      final g = await tester.startGesture(tester.getCenter(list), kind: PointerDeviceKind.mouse);
      await g.up();
      await tester.pumpAndSettle();
    }

    testWidgets('停在最底下选中文字：新行来了内容不动；取消选区以后回到最新一行，接着跟', (tester) async {
      final p = await open(tester, 200);
      final row = middleRow(tester);
      final y = yOf(tester, row);
      await select(tester, row);
      push(5);
      await tester.pumpAndSettle();
      expect(yOf(tester, row), y);
      await clear(tester);
      expect(p.pixels, p.maxScrollExtent);
      expect(yOf(tester, n - 1), isNotNull);
      push(5);
      await tester.pumpAndSettle();
      expect(yOf(tester, n - 1), isNotNull);
    }, variant: desktop);

    testWidgets('收满以后选中文字：最前面的行被丢掉时内容也不动', (tester) async {
      await open(tester, LogCubit.maxLogs);
      final row = middleRow(tester);
      final y = yOf(tester, row);
      await select(tester, row);
      push(5);
      await tester.pumpAndSettle();
      expect(yOf(tester, row), y);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('往上翻着看时选中再取消：留在原处，不拉到最底下', (tester) async {
      final p = await open(tester, 200);
      p.jumpTo(1000);
      await tester.pumpAndSettle();
      await select(tester, middleRow(tester));
      push(5);
      await clear(tester);
      expect(p.pixels, 1000);
    }, variant: desktop);

    testWidgets('选着文字按 End：照样到最底下', (tester) async {
      final p = await open(tester, 200);
      await select(tester, middleRow(tester));
      // 新来的行折成好几行，总高度一开始估得不准
      box.logs.add([for (var i = 0; i < 8; i++) ClientLog(level: 4, message: 'long ' * 60)]);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(p.pixels, p.maxScrollExtent);
    }, variant: desktop);

    testWidgets('选着文字时清空日志：之后来的新行照样跟着', (tester) async {
      await open(tester, 200);
      await select(tester, middleRow(tester));
      await tester.tap(find.byIcon(CsIcons.deleteSweep));
      await tester.pumpAndSettle();
      push(200);
      await tester.pumpAndSettle();
      expect(yOf(tester, n - 1), isNotNull);
    }, variant: desktop);
  });
}
