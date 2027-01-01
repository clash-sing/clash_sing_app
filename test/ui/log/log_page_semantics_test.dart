import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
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

/// 安卓上开着读屏看日志：滚动列表报给系统的「现在看到第几行」是这一行在整份日志里的序号。
void main() {
  setUp(SettingsStorage.mockInit);
  final android = TargetPlatformVariant.only(TargetPlatform.android);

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

  /// 现在看得见的第一行和最后一行是第几行。
  (int, int) shown(WidgetTester tester) {
    final view = tester.getRect(list);
    final rows = <int>[
      for (final e in find.textContaining(RegExp(r'line \d+;'), findRichText: true).evaluate())
        if (tester.getRect(find.byElementPredicate((x) => x == e)) case final r
            when r.bottom > view.top && r.top < view.bottom)
          int.parse(RegExp(r'line (\d+);').firstMatch((e.widget as RichText).text.toPlainText())![1]!),
    ]..sort();
    return (rows.first, rows.last);
  }

  /// 滚动列表报给系统的行号。
  int reported(WidgetTester tester) =>
      find.semantics.byPredicate((node) => node.getSemanticsData().scrollIndex != null).evaluate().single.getSemanticsData().scrollIndex!;

  /// 从最底下一段一段翻到最上面，每一处看一次。
  Future<List<({int first, int last, int index})>> walkUp(WidgetTester tester, ScrollPosition p) async {
    final seen = <({int first, int last, int index})>[];
    while (true) {
      final (first, last) = shown(tester);
      seen.add((first: first, last: last, index: reported(tester)));
      if (p.pixels <= p.minScrollExtent) return seen;
      p.jumpTo((p.pixels - 150).clamp(p.minScrollExtent, p.maxScrollExtent));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('从最底下翻到最上面：报的行号一直是看得见的行，越往上越小', (tester) async {
    final semantics = tester.ensureSemantics();
    final p = await open(tester, 200);
    final seen = await walkUp(tester, p);
    expect(seen.first.index, seen.first.first, reason: '在最底下');
    expect(seen.last.first, 0);
    for (final (i, s) in seen.indexed) {
      // 框架从列表分成两段的地方往外找第一个看得见的行：往上排的那一段里先找到的是靠下的行，
      // 所以报的行号可以比屏幕上的第一行大，但不超出这一屏
      expect(s.index, inInclusiveRange(s.first, s.last), reason: '看得见第 ${s.first} 到 ${s.last} 行时，读屏报的行号');
      if (i > 0) expect(s.index, lessThanOrEqualTo(seen[i - 1].index), reason: '往上翻，读屏报的行号变小');
    }
    semantics.dispose();
  }, variant: android);

  testWidgets('行数少、列表不分段：报的行号就是看得见的第一行', (tester) async {
    final semantics = tester.ensureSemantics();
    final p = await open(tester, 60);
    final seen = await walkUp(tester, p);
    expect(seen.length, greaterThan(3));
    for (final s in seen) {
      expect(s.index, s.first);
    }
    semantics.dispose();
  }, variant: android);
}
