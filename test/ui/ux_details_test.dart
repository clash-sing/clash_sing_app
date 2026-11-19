import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart';
import 'package:clash_sing_app/src/ui/subs/mobile/subs_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 几处体验细节的回归测试。
void main() {
  Widget app(Widget child, {Locale locale = const Locale('zh'), double scale = 1}) => MaterialApp(
    theme: lightTheme,
    scaffoldMessengerKey: scaffoldMessengerKey,
    locale: locale,
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: c!,
    ),
    home: Scaffold(body: child),
  );

  group('已连接时换订阅先问一句', () {
    Future<bool?> ask(WidgetTester tester, ProxyState state, {required String answer}) async {
      bool? result;
      await tester.pumpWidget(
        app(Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await confirmSwitchSubscription(context, name: '备用订阅', proxyState: state),
            child: const Text('go'),
          ),
        )),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      if (find.text('切换到「备用订阅」？').evaluate().isNotEmpty) {
        expect(find.text('当前连接会断开，再用新的订阅连上。'), findsOneWidget);
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
      }
      return result;
    }

    Future<List<int>> tapItem(WidgetTester tester, ProxyState state, {required int id, String? name = '备用订阅', String? answer}) async {
      final picked = <int>[];
      await tester.pumpWidget(
        app(Builder(
          builder: (context) => TextButton(
            onPressed: () => requestSwitchSubscription(context, id: id, currentId: 1, name: name, proxyState: state, select: picked.add),
            child: const Text('go'),
          ),
        )),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      if (answer != null) {
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
      }
      return picked;
    }

    testWidgets('点订阅块：已连接时点「取消」不换，点「切换」才换；点当前订阅不问也不换', (tester) async {
      expect(await tapItem(tester, const ProxyStarted(), id: 2, answer: '取消'), isEmpty);
      expect(await tapItem(tester, const ProxyStarted(), id: 2, answer: '切换'), [2]);
      expect(await tapItem(tester, const ProxyStarted(), id: 1), isEmpty);
      expect(find.text('切换到「备用订阅」？'), findsNothing);
      // 没连：不问，直接换
      expect(await tapItem(tester, const ProxyStopped(), id: 2), [2]);
    });

    testWidgets('订阅名取不到：标题不写成「切换到「」？」', (tester) async {
      await tapItem(tester, const ProxyStarted(), id: 2, name: null);
      expect(find.text('切换订阅？'), findsOneWidget);
      expect(find.textContaining('「」'), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tapItem(tester, const ProxyStarted(), id: 2, name: '  ');
      expect(find.text('切换订阅？'), findsOneWidget);
    });

    testWidgets('未连接：不问，直接换', (tester) async {
      expect(await ask(tester, const ProxyStopped(), answer: '取消'), isTrue);
    });
    testWidgets('已连接：问；点「取消」不换', (tester) async {
      expect(await ask(tester, const ProxyStarted(), answer: '取消'), isFalse);
    });
    testWidgets('已连接：问；点「切换」才换', (tester) async {
      expect(await ask(tester, const ProxyStarted(), answer: '切换'), isTrue);
    });
    testWidgets('连接中：也问', (tester) async {
      expect(await ask(tester, const ProxyStarting(), answer: '取消'), isFalse);
    });
  });

  group('带返回键和动作的标题', () {
    Future<void> loadRoboto() async {
      final loader = FontLoader('RobotoFlex');
      for (final w in [400, 500, 600, 700, 800]) {
        final f = File('assets/fonts/RobotoFlex-$w.ttf');
        if (f.existsSync()) loader.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await loader.load();
    }

    Widget title(String text) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 340,
        child: PageTitle(
          title: text,
          actions: [
            RoundIconButton(icon: CsIcons.moreHoriz, tooltip: 'a', onTap: () {}),
            RoundIconButton(icon: CsIcons.speed, tooltip: 'b', onTap: () {}),
            RoundIconButton(icon: CsIcons.add, tooltip: 'c', onTap: () {}),
          ],
        ),
      ),
    );

    testWidgets('英文、2 倍字号：标题不被省略号截断（先缩小，再不行折两行）', (tester) async {
      await tester.runAsync(loadRoboto);
      await tester.pumpWidget(app(title('Subscriptions'), locale: const Locale('en'), scale: 2));
      await tester.pumpAndSettle();
      final p = tester.renderObject<RenderParagraph>(find.text('Subscriptions'));
      expect(p.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('中文、默认字号：放得下，还是 24 号一行', (tester) async {
      await tester.pumpWidget(app(title('节点')));
      await tester.pumpAndSettle();
      final t = tester.widget<Text>(find.text('节点'));
      expect(t.style!.fontSize, 24);
      expect(t.maxLines, 1);
    });
  });

  group('日志级别面板', () {
    testWidgets('级别名：英文原词后面括注中文；英文界面只有原词', (tester) async {
      late S zh;
      await tester.pumpWidget(app(Builder(builder: (context) {
        zh = S.of(context);
        return const SizedBox();
      })));
      expect(logLevelLabel(zh, LogLevel.warn), 'WARN（警告）');
      expect(logLevelLabel(zh, LogLevel.error), 'ERROR（错误）');
      // 每一级都有括注，「OFF」也有
      for (final level in LogLevel.values) {
        expect(logLevelLabel(zh, level), matches(RegExp(r'^[A-Z]+（.+）$')), reason: level.name);
      }
      late S en;
      await tester.pumpWidget(app(Builder(builder: (context) {
        en = S.of(context);
        return const SizedBox();
      }), locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(logLevelLabel(en, LogLevel.warn), 'WARN');
    });
  });

  group('带动作的提示条', () {
    testWidgets('动作可点的范围不小于 48×48', (tester) async {
      await tester.pumpWidget(app(const SizedBox()));
      SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}));
      await tester.pumpAndSettle();
      final size = tester.getSize(find.widgetWithText(TextButton, '重新连接'));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      // 胶囊不因此变得比 48 高
      expect(tester.getSize(find.byKey(const ValueKey('toast'))).height, lessThanOrEqualTo(48.5));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
