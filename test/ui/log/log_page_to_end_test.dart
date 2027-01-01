import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/foundation.dart';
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

/// 跳到最底下：总高度是估出来的，排出末尾以后底往上缩，列表也直接停在最后一行，不空一块再弹回来。
void main() {
  setUp(SettingsStorage.mockInit);
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  late _LogSingBox box;
  late int n;
  final list = find.byKey(const ValueKey('logs-list'));

  /// 收 [count] 行；[long] 时每两行有一行折成三行。
  void push(int count, {bool long = false}) => box.logs.add([
    for (var i = 0; i < count; i++)
      ClientLog(level: 4, message: 'line ${n++};${long && n.isEven ? ' node-a example.com' * 6 : ''}'),
  ]);

  Future<ScrollPosition> open(WidgetTester tester, {bool long = false, int count = 300, bool settle = true}) async {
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
    push(count, long: long);
    await tester.pump();
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          // 主题按亮暗缓存，里面带着第一次建它时的平台：照这一次的平台写，滚动方式才对
          theme: appTheme(Brightness.light, connected: false).copyWith(platform: defaultTargetPlatform),
          locale: const Locale('zh'),
          home: LogPage(cubit: cubit),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    final p = tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;
    if (settle) expect(p.pixels, p.maxScrollExtent);
    return p;
  }

  Finder row(int i) => find.textContaining('line $i;', findRichText: true);

  /// 用鼠标在第 [i] 行上拖出一段选区。
  Future<void> select(WidgetTester tester, int i) async {
    final g = await tester.startGesture(
      tester.getRect(row(i).first).topLeft + const Offset(4, 8),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await g.moveBy(const Offset(60, 0));
    await tester.pump();
    await g.moveBy(const Offset(60, 0));
    await g.up();
    await tester.pumpAndSettle();
  }

  /// 用滚轮往上翻 [distance] 像素。
  Future<void> wheelUp(WidgetTester tester, ScrollPosition p, double distance) async {
    final from = p.pixels;
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.getCenter(list));
    for (var left = distance; left > 0; left -= 100) {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, -math.min(left, 100.0))));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(from - p.pixels, closeTo(distance, 1), reason: '往上翻了这么多');
  }

  /// 点一下列表：取消选区。
  Future<void> clear(WidgetTester tester) async {
    // 离上一次点得够久，不算成双击
    await tester.pump(const Duration(seconds: 1));
    final g = await tester.startGesture(tester.getCenter(list), kind: PointerDeviceKind.mouse);
    await g.up();
  }

  /// 从现在起逐帧看：一直不越过最底下，最后一行看得见。
  Future<void> expectStaysAtEnd(WidgetTester tester, ScrollPosition p) async {
    var worst = double.negativeInfinity;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      worst = math.max(worst, p.pixels - p.maxScrollExtent);
    }
    expect(worst, lessThanOrEqualTo(2), reason: '超出最底下最多多少');
    await tester.pumpAndSettle();
    expect(row(n - 1).hitTestable(), findsOneWidget, reason: '最后一行看得见');
  }

  for (final (count, long) in [(40, true), (70, true), (300, true), (300, false), (5, false)]) {
    testWidgets('第一次打开这一页（$count 行${long ? '，长短不一' : ''}）：第一帧就停在最后一行，之后不动', (tester) async {
      final p = await open(tester, long: long, count: count, settle: false);
      expect(row(n - 1).hitTestable(), findsOneWidget, reason: '第一帧就看得见最后一行');
      final last = tester.getBottomLeft(row(n - 1)).dy;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getBottomLeft(row(n - 1)).dy, last, reason: '第 ${i + 2} 帧');
      }
      await tester.pumpAndSettle();
      expect(p.pixels, p.maxScrollExtent);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));
  }

  testWidgets('往上翻一段再按 End：直接停在最后一行', (tester) async {
    final p = await open(tester);
    await wheelUp(tester, p, 2500);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await expectStaysAtEnd(tester, p);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('选着文字往上翻一段再按 End：直接停在最后一行', (tester) async {
    final p = await open(tester);
    await select(tester, 295);
    // 来了新行也不动：真的选上了
    final at = p.pixels;
    push(1);
    await tester.pumpAndSettle();
    expect(p.pixels, at, reason: '选着的时候不动');
    await wheelUp(tester, p, 2500);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await expectStaysAtEnd(tester, p);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('行高长短不一，选着文字时来了几十行短的，取消选择：直接停在最后一行', (tester) async {
    final p = await open(tester, long: true);
    await select(tester, 295);
    final at = p.pixels;
    push(60);
    await tester.pumpAndSettle();
    expect(p.pixels, at, reason: '选着的时候不动');
    await clear(tester);
    await expectStaysAtEnd(tester, p);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('行高长短不一，选着文字时来了几千行，取消选择：直接停在最后一行', (tester) async {
    final p = await open(tester, long: true);
    await select(tester, 295);
    push(2000, long: true);
    push(60);
    await tester.pumpAndSettle();
    await clear(tester);
    await expectStaysAtEnd(tester, p);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('行高长短不一，停在最底下时来了几十行短的：跟到最后一行', (tester) async {
    final p = await open(tester, long: true);
    push(60);
    await expectStaysAtEnd(tester, p);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('往上翻着看时来了新行：位置不动', (tester) async {
    final p = await open(tester, long: true);
    await wheelUp(tester, p, 2500);
    final at = p.pixels;
    for (var i = 0; i < 20; i++) {
      push(3);
      await tester.pump(const Duration(milliseconds: 16));
      expect(p.pixels, at);
    }
    await tester.pumpAndSettle();
    expect(p.pixels, at);
  }, variant: desktop);

  testWidgets('往上翻一点，用 PageDown、向下键走到最底下：不越过最后一行', (tester) async {
    final p = await open(tester);
    for (final (key, distance) in [(LogicalKeyboardKey.pageDown, 400.0), (LogicalKeyboardKey.arrowDown, 40.0)]) {
      await wheelUp(tester, p, distance);
      await tester.sendKeyEvent(key);
      await expectStaysAtEnd(tester, p);
    }
  }, variant: desktop);

  testWidgets('行高长短不一，用 PageDown 回到最后一行：再来新行时接着跟', (tester) async {
    final p = await open(tester, long: true);
    push(8);
    await tester.pumpAndSettle();
    for (final distance in [420.0, 450.0, 480.0]) {
      await wheelUp(tester, p, distance);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(p.pixels, p.maxScrollExtent, reason: '翻上去 $distance，一页就回到底');
      push(5);
      await tester.pumpAndSettle();
      expect(p.pixels, p.maxScrollExtent, reason: '翻上去 $distance 再回来，接着跟新行');
    }
  }, variant: desktop);

  testWidgets('行高长短不一，PageDown 停在离底不到一行：最后一行看得见，来了新行接着跟', (tester) async {
    final p = await open(tester, long: true);
    push(8);
    await tester.pumpAndSettle();
    var near = 0;
    for (var distance = 486.0; distance <= 504; distance += 3) {
      await wheelUp(tester, p, distance);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      final left = p.maxScrollExtent - p.pixels;
      if (left > 0 && left <= 24) near++;
      push(5);
      await tester.pumpAndSettle();
      if (left <= 24) expect(p.pixels, p.maxScrollExtent, reason: '翻上去 $distance，停在离底 $left');
      p.jumpTo(p.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(near, greaterThan(0), reason: '真的有停在离底不到一行的');
  }, variant: desktop);

  testWidgets('触控板往下滑过了底、还在弹回来时按 End：来了新行接着跟', (tester) async {
    final p = await open(tester);
    final g = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await g.panZoomStart(tester.getCenter(list));
    for (var i = 0; i < 6; i++) {
      await g.panZoomUpdate(tester.getCenter(list), pan: Offset(0, -40.0 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.panZoomEnd();
    await tester.pump(const Duration(milliseconds: 16));
    expect(p.pixels, greaterThan(p.maxScrollExtent), reason: '滑过了底');
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    push(5);
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));
}
