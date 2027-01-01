import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 空日志初态（levelFilters 空表）
LogState _emptyState() => LogState(
  isListening: false,
  logs: const [],
  levelFilters: const {},
);

void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('手机日志页：运行中但还没有日志时写明「还没有日志」，不留一整页空白', (tester) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vpnBloc = _StatefulFakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    addTearDown(vpnBloc.close);
    sl.registerSingleton<VpnBloc>(vpnBloc);
    addTearDown(() => sl.unregister<VpnBloc>());
    final logCubit = _FakeLogCubit(_emptyState());
    addTearDown(logCubit.close);

    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpnBloc,
        child: MaterialApp(
          theme: lightTheme,
          home: LogPage(cubit: logCubit),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    final l10n = S.of(tester.element(find.byType(LogPage)));
    expect(find.text(l10n.noLogsYet), findsOneWidget);
  });

  testWidgets('鼠标操作的平台：还没有日志时那一句上面有小猫，和别的页的空状态一个样子；手机上没有', (tester) async {
    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        tester.view.physicalSize = const Size(800, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final vpnBloc = _StatefulFakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
        addTearDown(vpnBloc.close);
        if (!sl.isRegistered<VpnBloc>()) {
          sl.registerSingleton<VpnBloc>(vpnBloc);
          addTearDown(() => sl.unregister<VpnBloc>());
        }
        final logCubit = _FakeLogCubit(_emptyState());
        addTearDown(logCubit.close);
        await tester.pumpWidget(
          BlocProvider<VpnBloc>.value(
            value: vpnBloc,
            child: MaterialApp(
              key: ValueKey(platform),
              theme: lightTheme,
              home: LogPage(cubit: logCubit),
              localizationsDelegates: S.localizationsDelegates,
              supportedLocales: S.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 50));
        final l10n = S.of(tester.element(find.byType(LogPage)));
        if (platform == TargetPlatform.windows) {
          expect(find.byType(EmptyMark), findsOneWidget);
          expect(tester.getRect(find.byType(EmptyMark)).bottom, lessThan(tester.getRect(find.text(l10n.noLogsYet)).top));
        } else {
          expect(find.byType(EmptyMark), findsNothing);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  testWidgets('鼠标操作的平台、没有日志也没连上：没连时写怎么才有日志，正在连、正在断开时和侧栏写一样的词', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => connectPreparing.value = false);
    try {
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final (state, preparing, expected) in [
        (const ProxyStopped(), false, '连接后才有日志'),
        // 点了连接，还在检查订阅：内核没动，侧栏已经写「连接中」
        (const ProxyStopped(), true, '连接中'),
        (const ProxyStarting(), false, '连接中'),
        (const ProxyStopping(), false, '正在断开'),
      ]) {
        final vpnBloc = _StatefulFakeVpnBloc(VpnState(proxyState: state));
        addTearDown(vpnBloc.close);
        sl.registerSingleton<VpnBloc>(vpnBloc);
        final logCubit = _FakeLogCubit(_emptyState());
        addTearDown(logCubit.close);
        await tester.pumpWidget(
          BlocProvider<VpnBloc>.value(
            value: vpnBloc,
            child: MaterialApp(
              key: UniqueKey(),
              theme: lightTheme,
              locale: const Locale('zh'),
              home: LogPage(cubit: logCubit),
              localizationsDelegates: S.localizationsDelegates,
              supportedLocales: S.supportedLocales,
            ),
          ),
        );
        await tester.pump();
        // 页面开着的时候才点的连接
        connectPreparing.value = preparing;
        await tester.pump();
        expect(find.text(expected), findsOneWidget, reason: '$state $preparing');
        expect(find.byType(EmptyMark), findsOneWidget, reason: '和「还没有日志」一个样子');
        connectPreparing.value = false;
        await tester.pumpWidget(const SizedBox());
        sl.unregister<VpnBloc>();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('深色、鼠标操作的平台：标题栏的圆形按钮用内容面上的填充色，看得出是按钮，「复制全部」平时没有底；手机不变', (tester) async {
    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        tester.view.physicalSize = const Size(800, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final vpnBloc = _StatefulFakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
        addTearDown(vpnBloc.close);
        if (!sl.isRegistered<VpnBloc>()) {
          sl.registerSingleton<VpnBloc>(vpnBloc);
          addTearDown(() => sl.unregister<VpnBloc>());
        }
        final logCubit = _FakeLogCubit(
          LogState(
            isListening: false,
            logs: const [SingBoxLog(log: 'info node-a example.com', level: LogLevel.info)],
            levelFilters: const {},
          ),
        );
        addTearDown(logCubit.close);
        await tester.pumpWidget(
          BlocProvider<VpnBloc>.value(
            value: vpnBloc,
            child: MaterialApp(
              key: ValueKey(platform),
              theme: darkTheme,
              home: LogPage(cubit: logCubit),
              localizationsDelegates: S.localizationsDelegates,
              supportedLocales: S.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 50));
        final tone = AppTone.of(tester.element(find.byType(LogPage)));
        final l10n = S.of(tester.element(find.byType(LogPage)));
        final filter = find.byWidgetPredicate((w) => w is RoundIconButton && w.tooltip == l10n.logLevel);
        final circle = tester
            .widgetList<Container>(find.descendant(of: filter, matching: find.byType(Container)))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.shape == BoxShape.circle);
        if (platform == TargetPlatform.windows) {
          expect(circle.color, DesktopLook.fill(tone), reason: '圆形按钮的底色和内容面几乎同色');
          // 带字的动作平时没有底，浅色和深色一样
          final copy = tester.widget<Container>(
            find.descendant(of: find.byKey(const ValueKey('logs-copy-all')), matching: find.byType(Container)).first,
          );
          expect((copy.decoration! as ShapeDecoration).color!.a, 0, reason: '「复制全部」平时画了底');
        } else {
          expect(circle.color, tone.card);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  group('暂停接收', () {
    Future<void> open(WidgetTester tester, TargetPlatform platform, {required bool listening, required bool rows}) async {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final vpnBloc = _StatefulFakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
      addTearDown(vpnBloc.close);
      if (!sl.isRegistered<VpnBloc>()) {
        sl.registerSingleton<VpnBloc>(vpnBloc);
        addTearDown(() => sl.unregister<VpnBloc>());
      }
      final logCubit = _PausedLogCubit(
        LogState(
          isListening: listening,
          logs: rows ? const [SingBoxLog(log: 'info node-a example.com', level: LogLevel.info)] : const [],
          levelFilters: const {},
        ),
      );
      addTearDown(logCubit.close);
      await tester.pumpWidget(
        BlocProvider<VpnBloc>.value(
          value: vpnBloc,
          child: MaterialApp(
            key: UniqueKey(),
            theme: lightTheme,
            home: LogPage(cubit: logCubit),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    testWidgets('鼠标操作的平台、还没有日志：那一句写已经暂停、怎么继续', (tester) async {
      try {
        await open(tester, TargetPlatform.windows, listening: false, rows: false);
        final l10n = S.of(tester.element(find.byType(LogPage)));
        expect(find.text(l10n.logsPausedEmpty), findsOneWidget);
        expect(find.text(l10n.noLogsYet), findsNothing);
        // 在接收：照旧写「还没有日志」
        await open(tester, TargetPlatform.windows, listening: true, rows: false);
        expect(find.text(l10n.noLogsYet), findsOneWidget);
        expect(find.text(l10n.logsPausedEmpty), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('鼠标操作的平台、列表有行：搜索框那一行写一句小一号的淡色「已暂停接收」；在接收时没有', (tester) async {
      try {
        await open(tester, TargetPlatform.windows, listening: false, rows: true);
        final l10n = S.of(tester.element(find.byType(LogPage)));
        final tone = AppTone.of(tester.element(find.byType(LogPage)));
        final note = find.text(l10n.logsPausedNote);
        expect(note, findsOneWidget);
        final style = tester.widget<Text>(note).style!;
        expect(style.fontSize, lessThan(13));
        expect(style.color, tone.mut);
        final search = tester.getRect(find.byKey(const ValueKey('logs-search')));
        final at = tester.getRect(note);
        expect(at.center.dy, closeTo(search.center.dy, 1), reason: '和搜索框在同一行');
        expect(at.left, greaterThan(search.right));
        await open(tester, TargetPlatform.windows, listening: true, rows: true);
        expect(find.text(l10n.logsPausedNote), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('手机：在接收时暂停键和旁边几颗一样，暂停了才用深蓝', (tester) async {
      try {
        for (final listening in [true, false]) {
          await open(tester, TargetPlatform.android, listening: listening, rows: true);
          final button = tester.widget<RoundIconButton>(find.byType(RoundIconButton).last);
          expect(button.primary, !listening);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('手机：暂停时不加这几句', (tester) async {
      try {
        await open(tester, TargetPlatform.android, listening: false, rows: false);
        final l10n = S.of(tester.element(find.byType(LogPage)));
        expect(find.text(l10n.noLogsYet), findsOneWidget);
        expect(find.text(l10n.logsPausedEmpty), findsNothing);
        await open(tester, TargetPlatform.android, listening: false, rows: true);
        expect(find.text(l10n.logsPausedNote), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

/// 手工构造 LogState，绕过真实 MMKV / 日志流依赖；
/// beginListening 覆写为仅记录调用。注意 state setter 受保护，故用内部字段。
class _FakeLogCubit extends LogCubit {
  _FakeLogCubit(this.initial) : super(singBox: NoopFlutterSingBox());

  final LogState initial;
  bool beginCalled = false;
  late LogState _current = initial;

  @override
  LogState get state => _current;

  @override
  void beginListening() {
    beginCalled = true;
    _current = _current.copyWith(isListening: true);
    // 和真的一样通知出去：页面上的列表跟着换成「在接收」
    emit(_current);
  }
}

/// 固定状态、不订阅内核流的 VpnBloc 替身
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}

/// 暂停着的日志：打开页面时不自动开始接收（按下的暂停不被取消）。
class _PausedLogCubit extends _FakeLogCubit {
  _PausedLogCubit(super.initial);

  @override
  void beginListening() => beginCalled = true;
}
