import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/home/service_install_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 上没有检测到系统服务时问装不装：点「安装服务」才装。
/// 安装要等管理员权限的确认，等的时候对话框写着在装；没装上时说一句。
void main() {
  late int calls;
  late Completer<bool> result;

  Future<void> open(WidgetTester tester) async {
    calls = 0;
    result = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showServiceInstallDialog(
                context,
                install: () {
                  calls++;
                  return result.future;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('两个键：以后再说、安装服务；不写检测状态那一行调试信息', (tester) async {
    await open(tester);
    expect(find.text('没有检测到系统服务'), findsOneWidget);
    expect(find.textContaining('clash_sing_service'), findsNothing);
    expect(find.text('以后再说'), findsOneWidget);
    expect(find.text('安装服务'), findsOneWidget);
    expect(find.textContaining('检测状态'), findsNothing);
    expect(find.textContaining('管理员权限'), findsOneWidget);
  });

  testWidgets('点「以后再说」：关掉，不装', (tester) async {
    await open(tester);
    await tester.tap(find.text('以后再说'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls, 0);
  });

  testWidgets('点「安装服务」：等的时候写着在装、键都收起；装好了自己关掉', (tester) async {
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    expect(calls, 1);
    expect(find.textContaining('正在安装服务'), findsOneWidget);
    expect(find.text('安装服务'), findsNothing);
    expect(find.text('以后再说'), findsNothing);
    result.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('装的过程中标题说「正在安装系统服务」，不再是「没有检测到系统服务」', (tester) async {
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    expect(find.text('正在安装系统服务'), findsOneWidget);
    expect(find.text('没有检测到系统服务'), findsNothing);
    result.complete(true);
    await tester.pumpAndSettle();
  });

  for (final (locale, text) in [
    (const Locale('en'), 'Installing system service'),
    (const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '正在安裝系統服務'),
  ]) {
    test('装的过程中标题的 $locale 文案', () {
      expect(lookupS(locale).serviceInstallingTitle, text);
    });
  }

  testWidgets('点「安装服务」以后按钮收起、换成「正在安装」：这一行读屏会播报（状态变了）', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    expect(
      find.semantics.byPredicate((n) => n.flagsCollection.isLiveRegion && n.label.contains('正在安装服务')),
      findsOneWidget,
    );
    result.complete(true);
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('没装上（例如在权限确认上点了否）：说清没有它就连不上；两个键：重试、关闭；点「关闭」关掉', (tester) async {
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    result.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    // 标题说结果，正文说后果和可能的原因，不重复「没有装上」
    expect(find.text('系统服务没有装上'), findsOneWidget);
    expect(find.text('没有检测到系统服务'), findsNothing);
    expect(find.textContaining('没有装上'), findsOneWidget);
    expect(find.text('没有系统服务就连不上。可能是在管理员权限确认上点了「否」。'), findsOneWidget);
    // 主动作是「重试」（实心的一颗），「关闭」是次要的
    expect(find.widgetWithText(FilledButton, '重试'), findsOneWidget);
    expect(find.widgetWithText(TextButton, '关闭'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls, 1);
  });

  testWidgets('从「正在安装」换成「没装上」：说明那一句读屏会播报（原地换掉的文字读屏不会自己读）', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    result.complete(false);
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate((n) => n.flagsCollection.isLiveRegion && n.label.contains('没有系统服务就连不上')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('没装上以后点「重试」：当场再装一次，等的时候写着在装；装好了自己关掉', (tester) async {
    await open(tester);
    await tester.tap(find.text('安装服务'));
    await tester.pump();
    result.complete(false);
    await tester.pumpAndSettle();
    result = Completer<bool>();
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(calls, 2);
    expect(find.textContaining('正在安装服务'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    expect(find.text('关闭'), findsNothing);
    result.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final (locale, text) in [
    (
      const Locale('en'),
      'Clash Sing cannot connect without the system service. You may have chosen No when asked for administrator permission.',
    ),
    (const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '沒有系統服務就連不上。可能是在管理員權限確認上點了「否」。'),
  ]) {
    test('没装上那一句的 $locale 文案', () {
      expect(lookupS(locale).serviceInstallFailed, text);
      expect(lookupS(locale).retry, isNotEmpty);
    });
  }
}
