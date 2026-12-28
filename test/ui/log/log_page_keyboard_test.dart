import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/foundation.dart';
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

/// 日志页只用键盘也能翻：PageUp、PageDown、Home、End、上下方向键。
void main() {
  setUp(SettingsStorage.mockInit);
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  late _LogSingBox box;
  late int n;
  late ValueNotifier<bool> shown;
  final other = FocusNode();
  tearDownAll(other.dispose);
  final list = find.byKey(const ValueKey('logs-list'));
  final search = find.byKey(const ValueKey('logs-search'));

  Future<void> push(WidgetTester tester, int count) async {
    box.logs.add([for (var i = 0; i < count; i++) ClientLog(level: 4, message: 'line ${n++};')]);
    await tester.pumpAndSettle();
  }

  ScrollPosition pos(WidgetTester tester) =>
      tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;

  /// 左边一颗别处的按钮（侧栏），右边是日志页；和主框架一样，没换到日志页时它留在树里、不接焦点。
  Future<void> pump(WidgetTester tester, {int rows = 300, bool open = true}) async {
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
    shown = ValueNotifier(open);
    addTearDown(shown.dispose);
    box.logs.add([for (var i = 0; i < rows; i++) ClientLog(level: 4, message: 'line ${n++};')]);
    await tester.pump();
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          locale: const Locale('zh'),
          home: Row(
            children: [
              TextButton(focusNode: other, onPressed: () => shown.value = true, child: const Text('去日志')),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: shown,
                  builder: (context, on, child) => TickerMode(
                    enabled: on,
                    child: ExcludeFocus(excluding: !on, child: child!),
                  ),
                  child: LogPage(cubit: cubit),
                ),
              ),
            ],
          ),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  /// 每个键各按一次，看列表动得对不对。开始时在最底下。
  Future<void> checkKeys(WidgetTester tester) async {
    final p = pos(tester);
    expect(p.pixels, p.maxScrollExtent);
    var at = p.pixels;
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(at - p.pixels, inInclusiveRange(20, 100), reason: '向上键走一点');
    at = p.pixels;
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(at - p.pixels, inInclusiveRange(p.viewportDimension * 0.5, p.viewportDimension), reason: 'PageUp 走将近一屏');
    at = p.pixels;
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(p.pixels - at, inInclusiveRange(20, 100), reason: '向下键走一点');
    await press(tester, LogicalKeyboardKey.home);
    expect(p.pixels, 0, reason: 'Home 到最早一行');
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(p.pixels, inInclusiveRange(p.viewportDimension * 0.5, p.viewportDimension), reason: 'PageDown 走将近一屏');
    await press(tester, LogicalKeyboardKey.end);
    expect(p.pixels, p.maxScrollExtent, reason: 'End 到最新一行');
  }

  testWidgets('打开日志页就能用', (tester) async {
    await pump(tester);
    await checkKeys(tester);
  }, variant: desktop);

  testWidgets('从别处换过来：焦点原来在侧栏的按钮上，按回车打开以后也能用', (tester) async {
    await pump(tester, open: false);
    other.requestFocus();
    await tester.pump();
    await press(tester, LogicalKeyboardKey.enter);
    await checkKeys(tester);
  }, variant: desktop);

  testWidgets('点过列表以后也能用', (tester) async {
    await pump(tester);
    other.requestFocus();
    await tester.pump();
    await tester.tapAt(tester.getCenter(list));
    await tester.pumpAndSettle();
    await checkKeys(tester);
  }, variant: desktop);

  testWidgets('打开时还没有日志，后来才有：也能用', (tester) async {
    await pump(tester, rows: 0);
    await push(tester, 300);
    await checkKeys(tester);
  }, variant: desktop);

  testWidgets('光标在搜索框里：Home、End、左右键移动光标，列表不动；PageUp、PageDown 翻列表；向下键走到列表里', (tester) async {
    await pump(tester);
    await tester.tap(search);
    await tester.enterText(find.descendant(of: search, matching: find.byType(TextField)), 'line');
    await tester.pumpAndSettle();
    final p = pos(tester);
    p.jumpTo(1000);
    await tester.pumpAndSettle();
    final text = tester.widget<EditableText>(find.descendant(of: search, matching: find.byType(EditableText))).controller;
    int caret() => text.selection.extentOffset;
    expect(caret(), 4);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(caret(), 3);
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await press(tester, LogicalKeyboardKey.home);
      expect(caret(), 0);
      await press(tester, LogicalKeyboardKey.end);
      expect(caret(), 4);
    } else {
      await press(tester, LogicalKeyboardKey.home);
      await press(tester, LogicalKeyboardKey.end);
    }
    expect(p.pixels, 1000);
    await press(tester, LogicalKeyboardKey.pageUp);
    expect(p.pixels, lessThan(1000));
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(p.pixels, 1000);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.home);
    expect(p.pixels, 0);
  }, variant: desktop);

  testWidgets('往上翻一下就不跟着新行走了；End 以后接着跟', (tester) async {
    await pump(tester);
    final p = pos(tester);
    await press(tester, LogicalKeyboardKey.arrowUp);
    final at = p.pixels;
    await push(tester, 5);
    expect(p.pixels, at);
    await press(tester, LogicalKeyboardKey.end);
    await push(tester, 5);
    expect(p.pixels, p.maxScrollExtent);
    expect(find.textContaining('line ${n - 1};', findRichText: true), findsOneWidget);
    await press(tester, LogicalKeyboardKey.home);
    await push(tester, 5);
    expect(p.pixels, 0);
  }, variant: desktop);

  testWidgets('行高不一样（长的折成好几行）时，End 也到真正的最后一行', (tester) async {
    await pump(tester);
    await press(tester, LogicalKeyboardKey.home);
    box.logs.add([for (var i = 0; i < 8; i++) ClientLog(level: 4, message: 'long ' * 60)]);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.end);
    final p = pos(tester);
    expect(p.pixels, p.maxScrollExtent);
  }, variant: desktop);

  testWidgets('焦点在页头的按钮上：上下键照旧换焦点，不滚列表', (tester) async {
    await pump(tester);
    await press(tester, LogicalKeyboardKey.tab);
    final button = FocusManager.instance.primaryFocus;
    final p = pos(tester);
    final at = p.pixels;
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus, isNot(button));
    expect(p.pixels, at);
  }, variant: desktop);

  testWidgets('带修饰键的组合不当作翻页', (tester) async {
    await pump(tester);
    final p = pos(tester);
    final at = p.pixels;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await press(tester, LogicalKeyboardKey.home);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(p.pixels, at);
  }, variant: desktop);

  testWidgets('打开日志页不抢安卓上的焦点', (tester) async {
    await pump(tester, open: false);
    other.requestFocus();
    await tester.pump();
    shown.value = true;
    await tester.pumpAndSettle();
    expect(other.hasPrimaryFocus, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('离开以后来了几千行，再回来：在最新一行，只排几屏的行', (tester) async {
    await pump(tester, rows: 30);
    shown.value = false;
    await tester.pumpAndSettle();
    await push(tester, 4000);
    var built = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget case Text(:final textSpan?) when textSpan.toPlainText().contains('line ')) built++;
    };
    try {
      shown.value = true;
      await tester.pumpAndSettle();
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    expect(find.textContaining('line ${n - 1};', findRichText: true).hitTestable(), findsOneWidget);
    expect(built, lessThan(400), reason: '回来时排的行数');
    // 前面的行都还在，接着来的也跟着
    await push(tester, 1);
    expect(pos(tester).pixels, pos(tester).maxScrollExtent);
    await press(tester, LogicalKeyboardKey.home);
    expect(find.textContaining('line 0;', findRichText: true).hitTestable(), findsOneWidget);
  }, variant: desktop);

  testWidgets('只比一屏多一点：按 Home 停在最上面，来了新行也不走', (tester) async {
    await pump(tester, rows: 60);
    final p = pos(tester);
    tester.view.physicalSize = Size(800, 700 + p.maxScrollExtent - p.minScrollExtent - 12);
    await tester.pumpAndSettle();
    expect(p.maxScrollExtent - p.minScrollExtent, closeTo(12, 4));
    expect(p.pixels, p.maxScrollExtent);
    await press(tester, LogicalKeyboardKey.home);
    expect(p.pixels, p.minScrollExtent);
    await push(tester, 1);
    expect(p.pixels, p.minScrollExtent);
  }, variant: desktop);
}
