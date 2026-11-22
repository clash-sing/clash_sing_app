import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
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

class _FixedLogCubit extends LogCubit {
  _FixedLogCubit() : super(singBox: NoopFlutterSingBox());

  LogState _current = LogState(isListening: false, logs: const [], levelFilters: const {});

  @override
  LogState get state => _current;

  @override
  void beginListening() => _current = _current.copyWith(isListening: true);
}

class _FixedVpnBloc extends VpnBloc {
  _FixedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 鼠标操作的平台上，日志级别的面板对读屏是一个有名字的对话框：打开时读出「日志等级」。
void main() {
  setUp(SettingsStorage.mockInit);

  Future<void> openPanel(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 800);
    addTearDown(tester.view.reset);
    final vpn = _FixedVpnBloc();
    addTearDown(vpn.close);
    sl.registerSingleton<VpnBloc>(vpn);
    addTearDown(() => sl.unregister<VpnBloc>());
    final logs = _FixedLogCubit();
    addTearDown(logs.close);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: LogPage(cubit: logs),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(CsIcons.filterList));
    await tester.pumpAndSettle();
  }

  /// 语义树里标了「这是一条路由的名字」的节点上写的名字。
  List<String> routeNames(WidgetTester tester) => [
    for (final node in find.semantics.byPredicate((n) => n.flagsCollection.namesRoute).evaluate()) node.label,
  ];

  testWidgets('Windows：面板的语义范围带路由名称，名字是面板的标题', (tester) async {
    final handle = tester.ensureSemantics();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await openPanel(tester);
      expect(find.byKey(const ValueKey('panel-dialog')), findsOneWidget);
      expect(routeNames(tester), contains('日志等级'), reason: '桌面的选项面板应带路由名称（面板的标题），读屏进入时才播报');
      final named = find.semantics.byPredicate((n) => n.flagsCollection.namesRoute && n.label == '日志等级').evaluate().single;
      expect(named.flagsCollection.scopesRoute, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('panel-dialog')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    }
  });

  testWidgets('触控的平台：还是从底部升起的面板，标题照常在', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await openPanel(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byKey(const ValueKey('panel-dialog')), findsNothing);
      expect(find.text('日志等级'), findsOneWidget);
      expect(routeNames(tester), isNot(contains('日志等级')));
    } finally {
      handle.dispose();
    }
  });
}
