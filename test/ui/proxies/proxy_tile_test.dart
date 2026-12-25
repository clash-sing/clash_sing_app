import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 节点列表里一块的行为：延迟怎么写、长名字怎么拆、选中怎么表达、能不能点。
void main() {
  test('节点页的双列只在系统字号接近默认时用：字号 1.15 倍（真机上的常见设置）起退回单列，名字才不被截成「香港…」', () {
    expect(proxiesGridFits(1.0), isTrue);
    expect(proxiesGridFits(1.05), isTrue);
    expect(proxiesGridFits(1.15), isFalse);
    expect(proxiesGridFits(1.3), isFalse);
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  const r = BorderRadius.all(Radius.circular(8));

  testWidgets('双列、同组有主行重名的节点：名字里「|」后面的部分写在第二行（分得开）', (tester) async {
    await pump(
      tester,
      const ProxyTile(name: '香港 | IEPL', delay: 0, tested: false, radius: r, compact: true, showSuffix: true),
    );
    expect(find.text('香港'), findsOneWidget);
    expect(find.text('IEPL'), findsOneWidget);
  });

  testWidgets('双列：有落点时第二行写落点，不写后半截', (tester) async {
    await pump(
      tester,
      const ProxyTile(
        name: '自动 | 低延迟',
        delay: 0,
        tested: false,
        radius: r,
        compact: true,
        showSuffix: true,
        via: 'node-a',
      ),
    );
    expect(find.text('→ node-a'), findsOneWidget);
    expect(find.text('低延迟'), findsNothing);
  });

  testWidgets('测过速的节点显示延迟数字和单位', (tester) async {
    await pump(tester, const ProxyTile(name: '🇯🇵 日本 03', delay: 83, tested: true, radius: r));
    expect(find.textContaining('83', findRichText: true), findsOneWidget);
    expect(find.textContaining('ms', findRichText: true), findsOneWidget);
  });

  testWidgets('没测过速的节点写「--」', (tester) async {
    await pump(tester, const ProxyTile(name: '🇯🇵 日本 01', delay: 0, tested: false, radius: r));
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('测过但没有结果的节点写「超时」', (tester) async {
    await pump(tester, const ProxyTile(name: '🇺🇸 美国 02', delay: 0, tested: true, radius: r));
    expect(find.text('超时'), findsOneWidget);
    expect(find.text('--'), findsNothing);
  });

  testWidgets('长名字按「|」拆成主行和副行；双列视图的副行写在第二行', (tester) async {
    await pump(
      tester,
      const Column(
        children: [
          ProxyTile(name: '🇺🇸 美国 洛杉矶 05 | IEPL 专线 | 2x 倍率', delay: 212, tested: true, radius: r),
          ProxyTile(name: '🇭🇰 香港 03 | 流媒体解锁', delay: 97, tested: true, compact: true, radius: r),
        ],
      ),
    );
    expect(find.text('🇺🇸 美国 洛杉矶 05'), findsOneWidget);
    expect(find.text('IEPL 专线 · 2x 倍率'), findsOneWidget);
    expect(find.text('🇭🇰 香港 03'), findsOneWidget);
    expect(find.text('流媒体解锁'), findsOneWidget);
  });

  group('双列：倍率常写在名字最后，格子窄也要看得到', () {
    // 手机上一格的宽度；高度和页面里一样钉死
    Future<List<String>> lines(WidgetTester tester, String name, {bool selected = false, String? via}) async {
      await pump(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 168,
            height: 48,
            child: ProxyTile(name: name, delay: 83, tested: true, compact: true, selected: selected, via: via, radius: r),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ProxyTile)).height, 48);
      final texts = find.descendant(of: find.byType(ProxyTile), matching: find.byType(Text));
      return [
        for (final e in texts.evaluate())
          ?(e.widget as Text).data,
      ];
    }

    bool cut(WidgetTester tester, String text) => tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

    testWidgets('没有「|」的长名字：第一行放不下的接到第二行', (tester) async {
      final [first, second] = await lines(tester, '香港 高级专线 01 2x');
      expect('$first $second', '香港 高级专线 01 2x');
      expect(second, endsWith('2x'));
      expect(cut(tester, first), isFalse);
      expect(cut(tester, second), isFalse);
    });

    testWidgets('有「|」的名字：第二行写后面的部分', (tester) async {
      expect(await lines(tester, '美国 05 | 2x'), ['美国 05', '2x']);
      expect(cut(tester, '2x'), isFalse);
    });

    testWidgets('第二行也放不下：从前面省略，留住末尾', (tester) async {
      final [first, second] = await lines(tester, '美国 05 | 专线 | 流媒体解锁 | 2x');
      expect(first, '美国 05');
      expect(second, startsWith('…'));
      expect(second, endsWith('2x'));
      expect(cut(tester, second), isFalse);
    });

    testWidgets('有空格时在空格处断开，不把词拆成两半', (tester) async {
      // 一行放得下 11 个字：硬断会断在「高级专线」中间
      expect(await lines(tester, '香港 IEPL 高级专线 2x'), ['香港 IEPL', '高级专线 2x']);
      final [_, second] = await lines(tester, '美国 05 | 专线 | 流媒体解锁 | 2x');
      expect(second, matches(RegExp(r'^…(流媒体解锁 · )?2x$')));
    });

    testWidgets('没有空格的长名字：放满一行再断开', (tester) async {
      final [first, second] = await lines(tester, '香港高级专线流媒体解锁节点01');
      expect(first.length, greaterThan(8));
      expect('$first$second', '香港高级专线流媒体解锁节点01');
    });

    testWidgets('放得下的短名字：只有第一行', (tester) async {
      expect(await lines(tester, '香港 01 2x'), ['香港 01 2x']);
    });

    testWidgets('选中前后在同一个地方换行', (tester) async {
      expect(
        await lines(tester, '香港 高级专线 01 2x', selected: true),
        await lines(tester, '香港 高级专线 01 2x'),
      );
    });

    testWidgets('有落点的分组：第二行仍写落点', (tester) async {
      expect(await lines(tester, '自动 | 2x', selected: true, via: '香港 01 | 2x'), ['自动', '→ 香港 01']);
    });
  });

  testWidgets('选中的节点在语义上标为已选', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      ProxyTile(name: '日本 03', delay: 58, tested: true, selected: true, radius: r, onTap: () {}),
    );
    expect(
      tester.getSemantics(find.byType(ProxyTile)),
      matchesSemantics(
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        label: '日本 03，延迟 58 毫秒',
      ),
    );
    handle.dispose();
  });

  testWidgets('可选的分组里点一下触发 onTap；不可选时不响应', (tester) async {
    var taps = 0;
    await pump(
      tester,
      Column(
        children: [
          ProxyTile(name: 'A', delay: 10, tested: true, radius: r, onTap: () => taps++),
          const ProxyTile(name: 'B', delay: 10, tested: true, radius: r),
        ],
      ),
    );
    await tester.tap(find.text('A'));
    await tester.tap(find.text('B'));
    expect(taps, 1);
  });

  testWidgets('双列视图里的分组：落到的节点写在副行「→ 节点名」，不接在名字后面被截掉；块高不变', (tester) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        // 测试用的方块字比真字体宽得多：给够宽度，只看「两行各自完整、格子高 48」
        child: SizedBox(
          width: 260,
          height: 48,
          child: ProxyTile(name: '♻️ 自动选择', via: '🇭🇰 香港 01 | IEPL', delay: 92, tested: true, compact: true, selected: true, radius: r),
        ),
      ),
    );
    expect(find.text('♻️ 自动选择'), findsOneWidget);
    expect(find.text('→ 🇭🇰 香港 01'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ProxyTile)).height, 48);
    // 副行是选中态的次要文字色（onSel 的 78%）
    final tone = AppTone.resolve(Brightness.light, connected: false);
    expect(tester.widget<Text>(find.text('→ 🇭🇰 香港 01')).style!.color, tone.onSel.withValues(alpha: 0.78));
    // 两行都没有被裁
    for (final t in ['♻️ 自动选择', '→ 🇭🇰 香港 01']) {
      expect(tester.renderObject<RenderParagraph>(find.text(t)).didExceedMaxLines, isFalse, reason: t);
    }
  });

  testWidgets('双列视图里没有落点的节点：名字只取主行，第二行没有「→」', (tester) async {
    await pump(
      tester,
      const SizedBox(width: 154, child: ProxyTile(name: '🇭🇰 香港 03 | 流媒体解锁', delay: 97, tested: true, compact: true, radius: r)),
    );
    expect(find.text('🇭🇰 香港 03'), findsOneWidget);
    expect(find.textContaining('→'), findsNothing);
  });
}
