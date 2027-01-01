import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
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

class _StoppedVpnBloc extends VpnBloc {
  _StoppedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStopped());
}

/// 日志页的级别筛选管的是看得到哪些行：关掉一个级别只是不显示，重新打开以后之前的行还在；
/// 「复制全部」复制的是显示出来的那些行。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('关掉 info 看不到 info 行，复制里也没有；再打开，之前的 info 行回来', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    try {
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final box = _LogSingBox();
      addTearDown(box.logs.close);
      final vpn = _StartedVpnBloc();
      addTearDown(vpn.close);
      sl.registerSingleton<VpnBloc>(vpn);
      addTearDown(() => sl.unregister<VpnBloc>());
      final cubit = LogCubit(singBox: box);
      addTearDown(cubit.close);
      cubit.beginListening();
      box.logs.add(const [ClientLog(level: 4, message: 'alpha-line'), ClientLog(level: 2, message: 'bravo-line')]);
      await tester.pump();
      await tester.pumpWidget(
        BlocProvider<VpnBloc>.value(
          value: vpn,
          child: MaterialApp(
            theme: lightTheme,
            locale: const Locale('zh'),
            home: LogPage(cubit: cubit),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('alpha-line'), findsOneWidget);

      Future<String?> copyAll() async {
        copied = null;
        await tester.tap(find.byKey(const ValueKey('logs-copy-all')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        return copied;
      }

      cubit.onFilterChanged(LogLevel.info, false);
      await tester.pumpAndSettle();
      expect(find.textContaining('alpha-line'), findsNothing);
      expect(find.textContaining('bravo-line'), findsOneWidget);
      final hidden = await copyAll();
      expect(hidden, contains('bravo-line'));
      expect(hidden, isNot(contains('alpha-line')));

      cubit.onFilterChanged(LogLevel.info, true);
      await tester.pumpAndSettle();
      expect(find.textContaining('alpha-line'), findsOneWidget, reason: '关掉之前收下的 info 行回来');
      final shown = await copyAll();
      expect(shown, contains('alpha-line'));
      expect(shown, contains('bravo-line'));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  // 级别全关掉时行还在：清空、搜索照旧在，断开以后也不写「服务未运行」「还没有日志」
  testWidgets('断开以后把级别全关掉：清空和搜索还在，不出现没有日志的那一屏', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final box = _LogSingBox();
      addTearDown(box.logs.close);
      final vpn = _StoppedVpnBloc();
      addTearDown(vpn.close);
      sl.registerSingleton<VpnBloc>(vpn);
      addTearDown(() => sl.unregister<VpnBloc>());
      final cubit = LogCubit(singBox: box);
      addTearDown(cubit.close);
      cubit.beginListening();
      box.logs.add(const [ClientLog(level: 4, message: 'alpha-line'), ClientLog(level: 2, message: 'bravo-line')]);
      await tester.pump();
      await tester.pumpWidget(
        BlocProvider<VpnBloc>.value(
          value: vpn,
          child: MaterialApp(
            theme: lightTheme,
            locale: const Locale('zh'),
            home: LogPage(cubit: cubit),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('bravo-line'), findsOneWidget);

      for (final level in LogLevel.values) {
        cubit.onFilterChanged(level, false);
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('alpha-line'), findsNothing);
      expect(find.textContaining('bravo-line'), findsNothing);
      expect(find.byIcon(CsIcons.deleteSweep), findsOneWidget);
      expect(find.byKey(const ValueKey('logs-search')), findsOneWidget);
      expect(find.text('服务未运行'), findsNothing);
      expect(find.text('还没有日志'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  // 「服务未运行」在桌面上指系统服务的故障：桌面上写怎么才有日志。手机照旧
  for (final (platform, text) in const [
    (TargetPlatform.windows, '连接后才有日志'),
    (TargetPlatform.macOS, '连接后才有日志'),
    (TargetPlatform.android, '服务未运行'),
  ]) {
    testWidgets('没连接也没有日志：$platform 写「$text」', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        tester.view.physicalSize = const Size(800, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final box = _LogSingBox();
        addTearDown(box.logs.close);
        final vpn = _StoppedVpnBloc();
        addTearDown(vpn.close);
        sl.registerSingleton<VpnBloc>(vpn);
        addTearDown(() => sl.unregister<VpnBloc>());
        final cubit = LogCubit(singBox: box);
        addTearDown(cubit.close);
        await tester.pumpWidget(
          BlocProvider<VpnBloc>.value(
            value: vpn,
            child: MaterialApp(
              theme: lightTheme,
              locale: const Locale('zh'),
              home: LogPage(cubit: cubit),
              localizationsDelegates: S.localizationsDelegates,
              supportedLocales: S.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
