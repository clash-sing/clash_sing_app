import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏里电源键上面的读数：连着时写走哪里，没连上时写为什么。
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: lightTheme,
      locale: const Locale('zh'),
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: Center(child: SizedBox(width: 176, child: child))),
    ),
  );

  testWidgets('连着：节点名（只取主行）、出站模式、上下行网速', (tester) async {
    await pump(tester, const DesktopStatus(node: 'node-a | IEPL', mode: '规则', uplink: '1.2 KB/s', downlink: '3.4 MB/s'));
    expect(find.text('node-a'), findsOneWidget);
    expect(find.text('规则'), findsOneWidget);
    expect(find.text('↓ 3.4 MB/s   ↑ 1.2 KB/s'), findsOneWidget);
  });

  testWidgets('网速还没有：只写出站模式', (tester) async {
    await pump(tester, const DesktopStatus(node: 'node-a', mode: '全局'));
    expect(find.text('全局'), findsOneWidget);
  });

  testWidgets('什么都没有（没连）：不占地方', (tester) async {
    await pump(tester, const DesktopStatus());
    expect(tester.getSize(find.byType(DesktopStatus)).height, 0);
  });

  testWidgets('没连上、原因已经写在页面中间时：这里不再写一遍，只留「看日志」', (tester) async {
    await pump(
      tester,
      DesktopStatus(failure: VpnErrorKind.other, reason: 'bind: address already in use', showReason: false, onLogs: () {}),
    );
    expect(find.byKey(const ValueKey('desktop-status-failure')), findsNothing);
    expect(find.text('bind: address already in use'), findsNothing);
    expect(find.text('看日志'), findsOneWidget);
  });

  testWidgets('没连上：写原因，不写节点和网速；「看日志」点了回调', (tester) async {
    var opened = 0;
    await pump(
      tester,
      DesktopStatus(failure: VpnErrorKind.ruleSetDownload, node: 'node-a', mode: '规则', onLogs: () => opened++),
    );
    expect(find.text('首次连接要下载分流规则，没有下载下来：检查网络后重试。'), findsOneWidget);
    expect(find.text('node-a'), findsNothing);
    await tester.tap(find.text('看日志'));
    expect(opened, 1);
  });

  testWidgets('很长的节点名：截断，不撑破侧栏', (tester) async {
    await pump(tester, const DesktopStatus(node: 'a-very-long-node-name-that-does-not-fit-in-the-sidebar-at-all', mode: '规则'));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(DesktopStatus)).width, lessThanOrEqualTo(176));
  });

  testWidgets('没连上、不是有固定说法的那两类：写具体原因，不重复「连接失败」', (tester) async {
    await pump(
      tester,
      const DesktopStatus(failure: VpnErrorKind.other, reason: 'dial tcp 203.0.113.7:443: i/o timeout'),
    );
    expect(find.text('dial tcp 203.0.113.7:443: i/o timeout'), findsOneWidget);
    expect(find.text('连接失败'), findsNothing);
  });

  testWidgets('英文、侧栏宽度：配置读不了的那一句提示很长，下面的原文至少露出一行（提示让人把原文发给提供方）', (tester) async {
    const raw = 'decode config: outbounds[4].transport: unknown transport type: xhttp';
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: const Scaffold(
          body: Center(
            child: SizedBox(width: 216, child: DesktopStatus(failure: VpnErrorKind.other, reason: raw)),
          ),
        ),
      ),
    );
    // 画出来的每一段里，原文开头所在的位置是否在最后一个画出来的字之前
    final paragraphs = tester.renderObjectList<RenderParagraph>(
      find.descendant(of: find.byKey(const ValueKey('desktop-status-failure')), matching: find.byType(RichText)),
    );
    final shown = paragraphs.any((p) {
      final start = p.text.toPlainText().indexOf(raw);
      if (start < 0) return false;
      final lastShown = p.getPositionForOffset(Offset(p.size.width, p.size.height - 1)).offset;
      return start < lastShown;
    });
    expect(shown, isTrue, reason: '提示句把行数占满时，原文一行都看不见');
  });

  testWidgets('没连上、拿不到原因：才写「连接失败」', (tester) async {
    await pump(tester, const DesktopStatus(failure: VpnErrorKind.other));
    expect(find.text('连接失败'), findsOneWidget);
  });

  testWidgets('网速：下行在前（放不下时被省略的是上行）', (tester) async {
    await pump(tester, const DesktopStatus(node: 'node-a', mode: '规则', uplink: '1.2 KB/s', downlink: '3.4 MB/s'));
    expect(find.text('↓ 3.4 MB/s   ↑ 1.2 KB/s'), findsOneWidget);
    expect(find.text('规则'), findsOneWidget);
  });

  group('侧栏底部那一块出现和撤掉', () {
    Widget host(Object kind, Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(width: 200, child: StatusReveal(kind: kind, child: child)),
          ),
        ),
      ),
    );
    const block = SizedBox(key: ValueKey('block'), height: 60, child: Text('node-a'));

    testWidgets('连上以后那一块是慢慢长出来的，不是一下子把上面的内容顶开；撤掉时也一样', (tester) async {
      await tester.pumpWidget(host('none', const SizedBox.shrink()));
      expect(tester.getSize(find.byType(StatusReveal)).height, 0);
      await tester.pumpWidget(host('on', block));
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.getSize(find.byType(StatusReveal)).height;
      expect(mid, inExclusiveRange(0, 60));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(StatusReveal)).height, 60);
      await tester.pumpWidget(host('none', const SizedBox.shrink()));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getSize(find.byType(StatusReveal)).height, inExclusiveRange(0, 60));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(StatusReveal)).height, 0);
      expect(find.text('node-a'), findsNothing);
    });

    testWidgets('内容变了、种类没变（节点换了、网速在跳）：不做过渡', (tester) async {
      await tester.pumpWidget(host('on', block));
      await tester.pumpWidget(host('on', const SizedBox(height: 60, child: Text('node-b'))));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('node-a'), findsNothing);
      expect(find.text('node-b'), findsOneWidget);
    });

    testWidgets('系统关了动画：直接出现', (tester) async {
      await tester.pumpWidget(host('none', const SizedBox.shrink(), still: true));
      await tester.pumpWidget(host('on', block, still: true));
      await tester.pump();
      expect(tester.getSize(find.byType(StatusReveal)).height, 60);
    });
  });
}
