import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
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

  testWidgets('深色、鼠标操作的平台：标题栏的圆形按钮和「复制全部」用内容面上的填充色，看得出是按钮；手机不变', (tester) async {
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
          expect(tester.widget<Capsule>(find.byKey(const ValueKey('logs-copy-all'))).color, DesktopLook.fill(tone));
        } else {
          expect(circle.color, tone.card);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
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
  }
}

/// 固定状态、不订阅内核流的 VpnBloc 替身
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}
