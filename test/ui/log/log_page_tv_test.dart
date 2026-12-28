import 'dart:async';
import 'dart:ui' show CheckedState;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';
import '../../helpers/tv_min_font.dart';

/// LogPage 的 TV 分支测试：
/// 1. 运行中渲染日志列表与清空/过滤按钮，postFrame 自动启动监听；
/// 2. 未运行时 IndexedStack 切到占位文案，不渲染日志，但已经在收；
/// 3. 过滤按钮弹出 AlertDialog 级别复选列表（showMenu 在 D-pad 下焦点体验不稳）。
/// 空日志初态（levelFilters 空表）
LogState _emptyState() => LogState(
  isListening: false,
  logs: const [],
  levelFilters: const {},
);

/// 两条不同级别的日志
LogState _twoLogsState() => LogState(
  isListening: false,
  logs: const [
    SingBoxLog(log: 'info 日志内容一', level: LogLevel.info),
    SingBoxLog(log: 'error 日志内容二', level: LogLevel.error),
  ],
  levelFilters: const {},
);

void main() {
  setUp(SettingsStorage.mockInit);
  /// 强制 isTv=true 渲染 TV 形态（视口取 TV 尺度 1280x720）
  Future<void> pumpLog(
    WidgetTester tester, {
    required ProxyState proxyState,
    LogCubit? logVM,
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = _StatefulFakeVpnBloc(VpnState(proxyState: proxyState));
    addTearDown(vpnBloc.close);
    // 页面 initState 经 get_it 读取运行状态（与生产接线一致）
    sl.registerSingleton<VpnBloc>(vpnBloc);
    addTearDown(() => sl.unregister<VpnBloc>());

    final logCubit = logVM ?? _FakeLogCubit(_emptyState());
    addTearDown(logCubit.close);


    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
          value: vpnBloc,
          child: MaterialApp(
            // 日志级别色取自 AppColors 主题扩展，须带 App 主题而非默认 ThemeData
            theme: lightTheme,
            home: LogPage(cubit: logCubit),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('运行中渲染日志列表与清空/过滤按钮', (tester) async {
    final vm = _FakeLogCubit(_twoLogsState());
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: vm);

    expect(find.byKey(const ValueKey('tv-log-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-log-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-log-toggle')), findsOneWidget);
    expect(find.textContaining('日志内容'), findsWidgets);
    // 与 mobile 版同款时机：首帧渲染完成后自动启动日志监听
    expect(vm.beginCalled, isTrue);
  });

  testWidgets('停在日志页时才连上（例如从通知或自动连接）：日志从第一行起就出来，不用再按「继续」', (tester) async {
    final box = _StreamBox();
    addTearDown(box.logs.close);
    final cubit = LogCubit(singBox: box, stripLevelPrefix: false);
    await pumpLog(tester, proxyState: const ProxyStopped(), logVM: cubit);

    // 连接途中内核写的第一行
    box.logs.add([ClientLog(level: 2, message: '连接途中的一行')]);
    await tester.pumpAndSettle();

    expect(find.textContaining('连接途中的一行'), findsOneWidget);
  });

  testWidgets('日志页、筛选对话框和提示条的字都不小于电视上最小的字号', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: _FakeLogCubit(_twoLogsState()));
    expectTvFontSizes(tester);
    final filter = find.byKey(const ValueKey('tv-log-filter'));
    SnackBarUtil.showError('内核命令出错', context: tester.element(filter));
    await tester.pumpAndSettle();
    expectTvFontSizes(tester);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text(LogLevel.trace.name), findsOneWidget);
    expectTvFontSizes(tester);
    await tester.pumpAndSettle(const Duration(seconds: 13));
  });

  testWidgets('提示条放在页头下面，不盖住页头右边的按钮', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());
    final chip = find.byKey(const ValueKey('tv-log-filter'));
    SnackBarUtil.showError('内核命令出错', context: tester.element(chip));
    await tester.pumpAndSettle();
    final toast = tester.getRect(find.byKey(const ValueKey('toast')));
    expect(toast.top, moreOrLessEquals(92, epsilon: 0.01));
    for (final key in ['tv-log-clear', 'tv-log-toggle', 'tv-log-filter']) {
      expect(tester.getRect(find.byKey(ValueKey(key))).overlaps(toast), isFalse, reason: key);
    }
    expect(toast.right, moreOrLessEquals(1280 - 48, epsilon: 0.01));
    await tester.pumpAndSettle(const Duration(seconds: 13));
  });

  testWidgets('打开时焦点落在筛选按钮上（不落在清空上，免得一按确认键就清掉）', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());

    FocusNode focusOf(String key) =>
        Focus.of(tester.element(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface))));
    expect(focusOf('tv-log-filter').hasFocus, isTrue);
    expect(focusOf('tv-log-clear').hasFocus, isFalse);
  });

  testWidgets('筛选对话框打开时焦点在第一个级别（TRACE）上', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());

    await tester.tap(find.byKey(const ValueKey('tv-log-filter')));
    await tester.pumpAndSettle();

    final row = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TvListItem>();
    expect((row?.title as Text?)?.data, LogLevel.trace.name);
  });

  testWidgets('筛选对话框里的级别拼成一组拼块', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());
    await tester.tap(find.byKey(const ValueKey('tv-log-filter')));
    await tester.pumpAndSettle();

    BorderRadius? radiusOf(String level) => tester.widget<TvListItem>(find.widgetWithText(TvListItem, level)).radius;
    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);
    expect(radiusOf(LogLevel.trace.name), const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(radiusOf(LogLevel.debug.name), const BorderRadius.all(small));
    expect(radiusOf(LogLevel.values.last.name), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
  });

  testWidgets('日志能用遥控器翻：从页头按下键进到日志里，上下键滚动；在最上面再按上键回到页头', (tester) async {
    final many = LogState(
      isListening: false,
      logs: [for (var i = 0; i < 200; i++) SingBoxLog(log: 'info 第 $i 行', level: LogLevel.info)],
      levelFilters: const {},
    );
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: _FakeLogCubit(many));
    final list = find.byKey(const ValueKey('tv-log-list'));
    FocusNode focusOf(String key) =>
        Focus.of(tester.element(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface))));
    ScrollPosition position() => tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;

    // 有新日志时停在最底下
    final bottom = position().pixels;
    expect(bottom, position().maxScrollExtent);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.descendant(of: list, matching: find.byType(TvSurface)))).hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(position().pixels, lessThan(bottom));

    // 一路翻到最上面，再按上键回到页头的按钮
    position().jumpTo(0);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focusOf('tv-log-filter').hasFocus || focusOf('tv-log-toggle').hasFocus || focusOf('tv-log-clear').hasFocus, isTrue);
  });

  // 级别全关掉时行还在：清空照旧能按，不写「还没有日志」
  testWidgets('级别全关掉：清空还能按，不出现「还没有日志」', (tester) async {
    final all = _twoLogsState();
    final vm = _FakeLogCubit(
      LogState(isListening: false, logs: all.logs, levelFilters: {for (final l in LogLevel.values) l: false}),
    );
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: vm);

    final context = tester.element(find.byType(LogPage));
    expect(find.textContaining('日志内容'), findsNothing);
    expect(find.text(S.of(context).noLogsYet), findsNothing);
    expect(tester.widget<TvChip>(find.byKey(const ValueKey('tv-log-clear'))).onActivate, isNotNull);
    // 列表区域写一句「没有匹配的日志」（和手机页一样），不是一块空白
    expect(find.text(S.of(context).noMatchingLogs), findsOneWidget);
  });

  testWidgets('断开以后收下的日志还在，能清空', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStopped(), logVM: _FakeLogCubit(_twoLogsState()));
    final l10n = S.of(tester.element(find.byType(LogPage)));
    expect(find.text(l10n.serviceNotRunning), findsNothing);
    expect(find.textContaining('日志内容'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 300));
    expect(Focus.of(tester.element(find.textContaining('日志内容').first)).hasFocus, isTrue, reason: '遥控器进得到列表里');
  });

  testWidgets('未运行、也没有日志时显示占位文案', (tester) async {
    final vm = _FakeLogCubit(_emptyState());
    await pumpLog(tester, proxyState: const ProxyStopped(), logVM: vm);

    final context = tester.element(find.byType(LogPage));
    expect(find.text(S.of(context).serviceNotRunning), findsOneWidget);
    // IndexedStack 切到未运行分支，日志列表不在可视树（skipOffstage 默认跳过）
    expect(find.textContaining('日志内容'), findsNothing);
  });

  testWidgets('筛选对话框：每个等级一行电视的行（不列 OFF），勾上的右边画 ✓；确认键切换，马上写进筛选表，不关对话框', (tester) async {
    final vm = _FakeLogCubit(LogState(isListening: false, logs: const [], levelFilters: const {LogLevel.warn: true}));
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: vm);

    await tester.tap(find.byKey(const ValueKey('tv-log-filter')));
    await tester.pumpAndSettle();

    expect(find.byType(CheckboxListTile), findsNothing);
    final rows = find.byType(TvListItem);
    expect(rows, findsNWidgets(LogLevel.values.length - 1));
    expect(find.widgetWithText(TvListItem, LogLevel.off.name), findsNothing);
    Finder checkIn(String level) => find.descendant(of: find.widgetWithText(TvListItem, level), matching: find.byIcon(CsIcons.check));
    expect(checkIn('WARN'), findsOneWidget);
    expect(checkIn('INFO'), findsNothing);

    // 焦点在 TRACE；↓↓ 到 INFO，确认键勾上
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(vm.filterCalls, [(LogLevel.info, true)]);
    expect(checkIn('INFO'), findsOneWidget);
    expect(rows, findsNWidgets(LogLevel.values.length - 1));
  });

  testWidgets('筛选对话框没有「确定」：标题下写一句说明，按返回键关掉，焦点回到「筛选」', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(LogPage));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(S.of(context).ok), findsNothing);
    expect(find.text(S.of(context).tvLogFilterNote), findsOneWidget);
    // 筛选只管显示：关掉的级别不显示，重新勾上还在；说明不能再写「已经显示的不变」
    expect(lookupS(const Locale('zh')).tvLogFilterNote, '关掉的级别不显示也不再收，重新勾上后关掉前的行回来；按返回键关闭');
    expect(lookupS(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')).tvLogFilterNote, '關掉的級別不顯示也不再收，重新勾選後關掉前的行回來；按返回鍵關閉');
    expect(lookupS(const Locale('en')).tvLogFilterNote, 'Unchecked levels are hidden and not collected; checking them again brings back the lines from before they were unchecked. Press Back to close.');

    // 遥控器的返回键在 Android 上走系统的「返回」（popRoute），不是按键事件
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      Focus.of(tester.element(find.descendant(of: find.byKey(const ValueKey('tv-log-filter')), matching: find.byType(TvSurface)))).hasFocus,
      isTrue,
    );
  });

  testWidgets('日志列表里按 ←：直接回到页头，不用先翻到最上面', (tester) async {
    final many = LogState(
      isListening: false,
      logs: [for (var i = 0; i < 200; i++) SingBoxLog(log: 'info 第 $i 行', level: LogLevel.info)],
      levelFilters: const {},
    );
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: _FakeLogCubit(many));
    final list = find.byKey(const ValueKey('tv-log-list'));
    FocusNode focusOf(Finder f) => Focus.of(tester.element(find.descendant(of: f, matching: find.byType(TvSurface))));
    ScrollPosition position() => tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusOf(list).hasFocus, isTrue);
    final at = position().pixels;
    expect(at, greaterThan(0));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(focusOf(list).hasFocus, isFalse);
    expect(
      ['tv-log-filter', 'tv-log-toggle', 'tv-log-clear'].any((k) => focusOf(find.byKey(ValueKey(k))).hasFocus),
      isTrue,
    );
    // 列表停在原处，没被翻到最上面
    expect(position().pixels, at);
  });

  testWidgets('日志列表拿到焦点时只画描边，不放大（放大以后整片字会晃、会糊）', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: _FakeLogCubit(_twoLogsState()));
    final list = find.byKey(const ValueKey('tv-log-list'));
    Focus.of(tester.element(find.descendant(of: list, matching: find.byType(TvSurface)))).requestFocus();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(paintedRectOf(tester, list), tester.getRect(find.descendant(of: list, matching: find.byType(TvSurface))));
  });


  testWidgets('筛选对话框在 960×540 上滚得动时：拿到焦点的级别放大后不被滚动区的边切掉', (tester) async {
    await pumpLog(tester, proxyState: const ProxyStarted());
    tester.view.physicalSize = const Size(960, 540);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tv-log-filter')));
    await tester.pumpAndSettle();
    final first = find.descendant(of: find.widgetWithText(TvListItem, LogLevel.trace.name), matching: find.byType(TvSurface));
    // 先确认这里真的会裁：内容比滚动区高
    final scroll = tester.state<ScrollableState>(find.ancestor(of: first, matching: find.byType(Scrollable)).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    expect(paintedRectOf(tester, first).width, greaterThan(tester.getSize(first).width));
    expectNotClipped(tester, first);

    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final last = find.descendant(of: find.widgetWithText(TvListItem, LogLevel.panic.name), matching: find.byType(TvSurface));
    expect(Focus.of(tester.element(last)).hasPrimaryFocus, isTrue);
    expectNotClipped(tester, last);

    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    expect(Focus.of(tester.element(first)).hasPrimaryFocus, isTrue);
    expectNotClipped(tester, first);
  });


  testWidgets('读屏：筛选里每个等级读出名字和勾没勾', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpLog(tester, proxyState: const ProxyStarted(), logVM: _FakeLogCubit(LogState(
      isListening: true,
      logs: const [],
      levelFilters: const {LogLevel.info: true},
    )));
    await tester.tap(find.byKey(const ValueKey('tv-log-filter')));
    await tester.pumpAndSettle();
    SemanticsData row(LogLevel level) => tester
        .getSemantics(find.ancestor(of: find.text(level.name), matching: find.byType(TvSurface)).first)
        .getSemanticsData();
    expect(row(LogLevel.info).label, LogLevel.info.name);
    expect(row(LogLevel.info).flagsCollection.isChecked, CheckedState.isTrue);
    expect(row(LogLevel.trace).flagsCollection.isChecked, CheckedState.isFalse);
    handle.dispose();
  });
}

/// 手工构造 LogState，绕过真实 MMKV / 日志流依赖；
/// beginListening 覆写为仅记录调用。注意 state setter 受保护，故用内部字段。
/// 日志流由测试来推
class _StreamBox extends NoopFlutterSingBox {
  final logs = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => logs.stream;
}

class _FakeLogCubit extends LogCubit {
  _FakeLogCubit(this.initial) : super(singBox: NoopFlutterSingBox());

  final LogState initial;
  bool beginCalled = false;
  late LogState _current = initial;
  final filterCalls = <(LogLevel, bool)>[];

  @override
  void onFilterChanged(LogLevel logLevel, bool isChecked) {
    filterCalls.add((logLevel, isChecked));
    super.onFilterChanged(logLevel, isChecked);
  }

  @override
  LogState get state => _current;

  @override
  void beginListening() {
    beginCalled = true;
    _current = _current.copyWith(isListening: true);
  }
}

/// 固定状态、不订阅内核流的 VpnBloc 替身
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}
