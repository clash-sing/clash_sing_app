import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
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

/// 已连接（手机上没连接时日志页不显示列表）
class _StartedVpnBloc extends VpnBloc {
  _StartedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 日志页（手机、平板、桌面同一页）：停在最底下时新来的行跟着看得见；往上翻了就不拽回去。
void main() {
  setUp(SettingsStorage.mockInit);

  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('$platform：打开时在最新一行；新行来了跟着；往上翻以后不动', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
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
        var n = 0;
        Future<void> push(int count) async {
          box.logs.add([for (var i = 0; i < count; i++) ClientLog(level: 4, message: 'INFO line ${n++}')]);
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
        ScrollPosition pos() => tester.state<ScrollableState>(find.byType(Scrollable).last).position;
        expect(pos().maxScrollExtent, greaterThan(0));
        expect(pos().pixels, pos().maxScrollExtent, reason: '打开时停在最新一行');

        await push(30);
        expect(pos().pixels, pos().maxScrollExtent, reason: '新行来了跟着');

        pos().jumpTo(0);
        await tester.pump();
        await push(30);
        expect(pos().pixels, 0, reason: '往上翻着看时不拽回去');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
  /// 打开日志页（Windows 形态：有搜索框），先收 [first] 行。
  Future<({LogCubit cubit, Future<void> Function(int) push, ScrollPosition Function() pos, String Function() last})>
  openPage(WidgetTester tester, {int first = 200}) async {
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
    Future<void> push(int count) async {
      box.logs.add([for (var i = 0; i < count; i++) ClientLog(level: 4, message: 'INFO line ${n++} end')]);
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    await push(first);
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
      cubit: cubit,
      push: push,
      pos: () => tester.state<ScrollableState>(find.byType(Scrollable).last).position,
      last: () => 'line ${n - 1} end',
    );
  }

  /// 最新一行在列表的可见区里。
  void expectLatestVisible(WidgetTester tester, String latest) {
    final row = find.textContaining(latest, findRichText: true);
    expect(row, findsOneWidget, reason: '最新一行应该排出来了');
    final view = tester.getRect(find.byType(Scrollable).last);
    final rect = tester.getRect(row);
    expect(rect.top >= view.top && rect.bottom <= view.bottom, isTrue, reason: '最新一行应该在可见区里');
  }

  testWidgets('往上翻着看时清空，再来一屏以上的新日志：跟着最新一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      page.pos().jumpTo(0);
      await tester.pump();
      await tester.tap(find.byWidgetPredicate((w) => w is RoundIconButton && w.tooltip == '清空日志'));
      await tester.pumpAndSettle();
      expect(page.cubit.state.logs, isEmpty);
      await page.push(200);
      await tester.pumpAndSettle();
      expectLatestVisible(tester, page.last());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('往上翻着看时搜索到零行、再清掉搜索词，之后来新行：跟着最新一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      page.pos().jumpTo(0);
      await tester.pump();
      final search = find.descendant(
        of: find.byKey(const ValueKey('logs-search')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(search, 'no-such-text');
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsNWidgets(1), reason: '搜索没有结果：列表换成说明文字');
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await page.push(30);
      await tester.pumpAndSettle();
      expectLatestVisible(tester, page.last());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('往上翻着看时搜索到一屏以内，再清掉搜索词，之后来新行：跟着最新一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final page = await openPage(tester);
      page.pos().jumpTo(0);
      await tester.pump();
      final search = find.descendant(
        of: find.byKey(const ValueKey('logs-search')),
        matching: find.byType(EditableText),
      );
      // 只剩一行：列表还在，但没有可以滚的距离
      await tester.enterText(search, 'line 1 end');
      await tester.pumpAndSettle();
      expect(page.pos().maxScrollExtent, 0);
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await page.push(30);
      await tester.pumpAndSettle();
      expectLatestVisible(tester, page.last());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  // 收满 5000 行时第一次打开：只排得看得见的那些行，不为了到最底下把每一行都排一遍（那样要停一两秒）
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('$platform：收满以后打开、按 Home 和 End，都只排几屏的行', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      var built = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget case Text(:final textSpan?) when textSpan.toPlainText().contains('line ')) built++;
      };
      try {
        final page = await openPage(tester, first: LogCubit.maxLogs);
        expect(page.pos().pixels, page.pos().maxScrollExtent);
        expectLatestVisible(tester, page.last());
        expect(built, lessThan(400), reason: '打开时排的行数');

        if (platform != TargetPlatform.windows) return;
        built = 0;
        await tester.sendKeyEvent(LogicalKeyboardKey.home);
        await tester.pumpAndSettle();
        expectLatestVisible(tester, 'line 0 end');
        expect(page.pos().pixels, page.pos().minScrollExtent);
        expect(built, lessThan(400), reason: '到最上面排的行数');

        built = 0;
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pumpAndSettle();
        expect(page.pos().pixels, page.pos().maxScrollExtent);
        expectLatestVisible(tester, page.last());
        expect(built, lessThan(400), reason: '回到最底下排的行数');
      } finally {
        debugOnRebuildDirtyWidget = null;
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('窗口拉得很高时，行还是从最上面排到最底下，不留空', (tester) async {
    final page = await openPage(tester, first: 400);
    tester.view.physicalSize = const Size(800, 3000);
    await tester.pumpAndSettle();
    expect(page.pos().pixels, page.pos().maxScrollExtent);
    expectLatestVisible(tester, page.last());
    final last = tester.getRect(find.textContaining(page.last(), findRichText: true));
    expect(last.bottom, greaterThan(2900));
  });
}
