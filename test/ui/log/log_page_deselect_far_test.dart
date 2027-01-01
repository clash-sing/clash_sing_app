import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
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

/// 选着文字时来了几千行，再取消选择：回到最新一行，中间的行不排。
void main() {
  setUp(SettingsStorage.mockInit);
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  late _LogSingBox box;
  late int n;
  final list = find.byKey(const ValueKey('logs-list'));

  void push(int count) =>
      box.logs.add([for (var i = 0; i < count; i++) ClientLog(level: 4, message: 'line ${n++};')]);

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
    push(rows);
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

  Finder row(int i) => find.textContaining('line $i;', findRichText: true);

  /// 用鼠标在第 [i] 行上拖出一段选区。
  Future<void> select(WidgetTester tester, int i) async {
    final g = await tester.startGesture(
      tester.getRect(row(i).first).centerLeft + const Offset(4, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await g.moveBy(const Offset(60, 0));
    await tester.pump();
    await g.moveBy(const Offset(60, 0));
    await g.up();
    await tester.pumpAndSettle();
  }

  /// 点一下列表：取消选区。返回这期间排了多少行。
  Future<int> clear(WidgetTester tester) async {
    // 离上一次点得够久，不算成双击
    await tester.pump(const Duration(seconds: 1));
    var built = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget case Text(:final textSpan?) when textSpan.toPlainText().contains('line ')) built++;
    };
    try {
      final g = await tester.startGesture(tester.getCenter(list), kind: PointerDeviceKind.mouse);
      await g.up();
      await tester.pumpAndSettle();
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    return built;
  }

  testWidgets('停在最底下选中文字，来了几千行，取消选择：到真正的最后一行，只排几屏的行，接着跟', (tester) async {
    final p = await open(tester, 200);
    await select(tester, 190);
    final y = tester.getTopLeft(row(190)).dy;
    push(4000);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row(190)).dy, y, reason: '选着的时候不动');
    final built = await clear(tester);
    expect(p.pixels, p.maxScrollExtent);
    expect(row(n - 1).hitTestable(), findsOneWidget);
    expect(built, lessThan(400), reason: '取消选择时排的行数');
    push(5);
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
    expect(row(n - 1).hitTestable(), findsOneWidget);
  }, variant: desktop);

  testWidgets('往上翻着看时选中文字，来了几千行，取消选择：位置不动', (tester) async {
    final p = await open(tester, 200);
    p.jumpTo(p.maxScrollExtent - 1000);
    await tester.pumpAndSettle();
    final at = p.pixels;
    final reading = int.parse(
      RegExp(r'line (\d+);').firstMatch(tester.widgetList<RichText>(find.textContaining(RegExp(r'line \d+;'), findRichText: true).hitTestable()).first.text.toPlainText())![1]!,
    );
    final y = tester.getTopLeft(row(reading)).dy;
    await select(tester, reading);
    push(4000);
    await tester.pumpAndSettle();
    await clear(tester);
    expect(p.pixels, at);
    expect(tester.getTopLeft(row(reading)).dy, y);
  }, variant: desktop);

  testWidgets('选着文字，来了几千行，再全选：选中的行还在，复制得出来', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester, 200);
    await select(tester, 190);
    push(4000);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(copied, stringContainsInOrder(['line 189;', 'line 190;', 'line 191;']));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('选着文字，来了一两百行，再全选：正在看的行不离开', (tester) async {
    final p = await open(tester, 200);
    await select(tester, 190);
    push(150);
    await tester.pumpAndSettle();
    final at = p.pixels;
    final y = tester.getTopLeft(row(190)).dy;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(p.pixels, at);
    expect(tester.getTopLeft(row(190)).dy, y);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('往上翻着看时来了很多行，再用触控板甩到最底下，还在动的时候又来几行：列表不空出一块', (tester) async {
    final p = await open(tester, 200);
    p.jumpTo(p.maxScrollExtent - 1000);
    await tester.pumpAndSettle();
    push(1000);
    await tester.pumpAndSettle();
    // 总高度是估出来的：走近一次准一些
    for (var i = 0; i < 6; i++) {
      p.jumpTo(p.maxScrollExtent - 600);
      await tester.pumpAndSettle();
    }
    await tester.trackpadFling(list, const Offset(0, -300), 4000);
    var frames = 0;
    // 停在离最底下不到 24 像素、还在动的那一刻
    while (p.pixels < p.maxScrollExtent - 24 && frames++ < 2000) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(p.isScrollingNotifier.value, isTrue, reason: '还在动');
    var worst = 0.0;
    for (var i = 0; i < 60; i++) {
      if (i % 5 == 0) push(3);
      await tester.pump(const Duration(milliseconds: 16));
      worst = math.max(worst, p.pixels - p.maxScrollExtent);
    }
    expect(worst, lessThan(300), reason: '超出最底下最多多少');
    await tester.pumpAndSettle();
    expect(p.pixels, p.maxScrollExtent);
    expect(row(n - 1).hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('离最底下很远、还在往下甩的时候按 End：直接到最后一行，列表不空出一块', (tester) async {
    final p = await open(tester, 200);
    p.jumpTo(p.maxScrollExtent - 1000);
    await tester.pumpAndSettle();
    push(3000);
    await tester.pumpAndSettle();
    await tester.trackpadFling(list, const Offset(0, -300), 4000);
    await tester.pump(const Duration(milliseconds: 50));
    expect(p.isScrollingNotifier.value, isTrue, reason: '还在动');
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(p.pixels, p.maxScrollExtent);
    expect(row(n - 1).hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
