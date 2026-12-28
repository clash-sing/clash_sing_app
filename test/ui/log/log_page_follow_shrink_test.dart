import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/foundation.dart';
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

/// 已连接（手机上没连接时日志页不显示列表）
class _StartedVpnBloc extends VpnBloc {
  _StartedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 日志页：往上翻着看时用搜索让列表变短，位置被挪到新的底部，就和自己滚到底部一样接着跟。
void main() {
  setUp(SettingsStorage.mockInit);

  /// 打开日志页（Windows 形态：有搜索框），先收 200 行：双数行含 alpha，单数行含 beta。
  /// push 收 [count] 行，[tag] 为空时双数 alpha、单数 beta，否则每行都含 [tag]。
  Future<({Future<void> Function(int, [String?]) push, ScrollPosition Function() pos, String Function() last})>
  openPage(WidgetTester tester) async {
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
    var n = 0;
    Future<void> push(int count, [String? tag]) async {
      box.logs.add([
        for (var i = 0; i < count; i++)
          ClientLog(level: 4, message: 'INFO ${tag ?? (n.isEven ? 'alpha' : 'beta')} line ${n++} end'),
      ]);
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    await push(200);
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
    return (
      push: push,
      pos: () => tester.state<ScrollableState>(find.byType(Scrollable).last).position,
      last: () => 'line ${n - 1} end',
    );
  }

  Finder searchField() =>
      find.descendant(of: find.byKey(const ValueKey('logs-search')), matching: find.byType(EditableText));

  /// 最新一行在列表的可见区里。
  void expectLatestVisible(WidgetTester tester, String latest) {
    final row = find.textContaining(latest, findRichText: true);
    expect(row, findsOneWidget, reason: '最新一行应该排出来了');
    final view = tester.getRect(find.byType(Scrollable).last);
    final rect = tester.getRect(row);
    expect(rect.top >= view.top && rect.bottom <= view.bottom, isTrue, reason: '最新一行应该在可见区里');
  }

  testWidgets('往上翻到靠下的位置，搜索使列表变短、位置被挪到新的底部，之后来匹配的新行：跟着最新一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      final viewport = page.pos().viewportDimension;
      // 离底一屏：已经不跟了，但这个位置比只剩一半行时的底还靠下
      page.pos().jumpTo(page.pos().maxScrollExtent - viewport);
      await tester.pump();
      final before = page.pos().pixels;
      await tester.enterText(searchField(), 'alpha');
      await tester.pumpAndSettle();
      expect(page.pos().maxScrollExtent, greaterThan(0), reason: '搜索后的列表仍超过一屏');
      expect(page.pos().maxScrollExtent, lessThan(before), reason: '原来的位置越过了新的底部');
      await page.push(30, 'alpha');
      await tester.pumpAndSettle();
      expectLatestVisible(tester, page.last());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('往上翻到离底很远，搜索使列表变短但位置仍离底很远，之后来匹配的新行：不拽回去', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      page.pos().jumpTo(page.pos().minScrollExtent);
      await tester.pumpAndSettle();
      await tester.enterText(searchField(), 'alpha');
      await tester.pumpAndSettle();
      final at = page.pos().pixels;
      expect(page.pos().maxScrollExtent - at, greaterThan(page.pos().viewportDimension));
      await page.push(30, 'alpha');
      await tester.pumpAndSettle();
      expect(page.pos().pixels, at, reason: '往上翻着看时不拽回去');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('往上翻到离底几屏，来新行使底部变远：不拽回去', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      final at = page.pos().maxScrollExtent - 2 * page.pos().viewportDimension;
      page.pos().jumpTo(at);
      await tester.pump();
      await page.push(30);
      await tester.pumpAndSettle();
      expect(page.pos().pixels, at, reason: '往上翻着看时不拽回去');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
