import 'dart:io';

import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme, Locale locale = const Locale('zh')}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? lightTheme,
        locale: locale,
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
    // 用 App 自己的字体量：一行放得下几个字，和手机上接近
    setUpAll(() async {
      for (final (family, weights) in [
        ('RobotoFlex', [400, 500, 600, 700, 800]),
        ('RobotoFlexWide', [800]),
        ('CsSansSC', [400, 700]),
      ]) {
        final loader = FontLoader(family);
        for (final weight in weights) {
          loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$family-$weight.ttf').readAsBytesSync())));
        }
        await loader.load();
      }
    });

    // 手机上一格的宽度；高度和页面里一样钉死，跟着字号放大
    Future<List<String>> lines(
      WidgetTester tester,
      String name, {
      bool selected = false,
      String? via,
      int delay = 83,
      bool tested = true,
      Locale locale = const Locale('zh'),
      double width = 154,
      double textScale = 1,
      bool boldText = false,
    }) async {
      await pump(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), boldText: boldText),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                height: 48 * textScale,
                child: ProxyTile(
                  name: name,
                  delay: delay,
                  tested: tested,
                  compact: true,
                  selected: selected,
                  via: via,
                  radius: r,
                ),
              ),
            ),
          ),
        ),
        theme: lightTheme.copyWith(textTheme: lightTheme.textTheme.apply(fontFamilyFallback: ['CsSansSC'])),
        locale: locale,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ProxyTile)).height, 48 * textScale);
      final texts = find.descendant(of: find.byType(ProxyTile), matching: find.byType(Text)).evaluate();
      final latency = find.descendant(of: find.byType(LatencyText), matching: find.byType(Text)).evaluate().toSet();
      return [
        for (final e in texts)
          if (!latency.contains(e)) ?(e.widget as Text).data,
      ];
    }

    bool cut(WidgetTester tester, String text) => tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

    double widthOf(WidgetTester tester, String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).getMaxIntrinsicWidth(double.infinity);
    double lineWidth(WidgetTester tester, String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).constraints.maxWidth;

    testWidgets('没有「|」的长名字：第一行放不下的接到第二行', (tester) async {
      final [first, second] = await lines(tester, '香港 高级专线 流媒体 01 2x');
      expect('$first $second', '香港 高级专线 流媒体 01 2x');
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
      // 按字断会断在「高级专线」中间
      expect(await lines(tester, '香港 IEPL 01 高级专线 2x'), ['香港 IEPL 01', '高级专线 2x']);
      final [_, second] = await lines(tester, '美国 05 | 高级专线 | 流媒体 | 2x');
      expect(second, '…流媒体 · 2x');
    });

    testWidgets('没有空格的长名字：放满一行再断开', (tester) async {
      final [first, second] = await lines(tester, '香港高级专线流媒体解锁节点01');
      expect(first.length, greaterThan(8));
      expect('$first$second', '香港高级专线流媒体解锁节点01');
    });

    testWidgets('空格前的内容不到半行宽：不在那里断开，放满一行', (tester) async {
      // 国旗一个字占四个码元：按码元数「🇭🇰 HK」过半，按宽度不到一半
      const name = '🇭🇰 HK 香港高级专线流媒体 2x';
      final [first, second] = await lines(tester, name);
      expect(widthOf(tester, first), greaterThan(lineWidth(tester, first) / 2), reason: '第一行「$first」空出一半以上');
      expect('$first$second', name);
      expect(cut(tester, first), isFalse);
      expect(await lines(tester, name, selected: true), [first, second]);
      expect(cut(tester, first), isFalse);
    });

    testWidgets('空格前的内容占到半行宽：国旗开头的名字也在空格处断开', (tester) async {
      expect(await lines(tester, '🇭🇰 香港 A01 原生高级专线 2x'), ['🇭🇰 香港 A01', '原生高级专线 2x']);
    });

    testWidgets('国旗后面是一个长词：第一行不能只剩国旗', (tester) async {
      for (final name in ['🇭🇰 HongKong_VIP_001 2x', '🇭🇰 HongKongVIP_0001 2x', '👨‍👩‍👧‍👦 HongKongVIP001 2x']) {
        final [first, second] = await lines(tester, name);
        expect(widthOf(tester, first), greaterThan(lineWidth(tester, first) / 2), reason: '第一行只有「$first」');
        expect(cut(tester, first), isFalse);
        expect('$first$second', name);
        expect(cut(tester, second), isFalse);
      }
    });

    testWidgets('第一行已经过半：仍在连字符后面断开', (tester) async {
      expect(await lines(tester, '🇭🇰 HongKong-Premium-01 2x'), ['🇭🇰 HongKong-', 'Premium-01 2x']);
    });

    testWidgets('放满一行时按字断开，不切断国旗', (tester) async {
      // 引号和里面的国旗连成一个词：第一行剩下的宽度放得下引号，放不下第二面国旗
      final [first, second] = await lines(tester, '🇭🇰 HongKongAbcde"🇯🇵" 2x');
      expect([first, second], ['🇭🇰 HongKongAbcde"', '🇯🇵" 2x']);
      expect(cut(tester, first), isFalse);
    });

    testWidgets('第二行省略到正好从一个词写起：保留这个词', (tester) async {
      // 「…流媒体 IEPL 2x」正好放得下，再多一个空格就放不下
      final [_, second] = await lines(tester, '美国 05 | 高级专线 流媒体 IEPL 2x', width: 155);
      expect(second, '…流媒体 IEPL 2x');
      expect(widthOf(tester, second), greaterThan(lineWidth(tester, second) - 2.5));
      expect(cut(tester, second), isFalse);
    });

    testWidgets('第二行省略到词中间：从下一个词写起', (tester) async {
      final [_, second] = await lines(tester, '美国 05 | 高级专线 流媒体 解锁节点 2x');
      expect(second, '…解锁节点 2x');
      expect(cut(tester, second), isFalse);
    });

    testWidgets('第二行省略到长词的中间：留着后半个词，不只剩倍率', (tester) async {
      final [_, second] = await lines(tester, '美国 05 | 高级专线流媒体解锁 2x');
      expect(second, '…流媒体解锁 2x');
      expect(cut(tester, second), isFalse);
    });

    testWidgets('第二行省略到空格：去掉开头的空格', (tester) async {
      final [_, second] = await lines(tester, '美国 05 | 高级专线 流媒体解锁 2x');
      expect(second, '…流媒体解锁 2x');
      expect(cut(tester, second), isFalse);
    });

    testWidgets('第二行省略时不从数字中间切开：「0.5倍」不能写成「…5倍」', (tester) async {
      for (final width in [154.0, 155.0]) {
        final [_, second] = await lines(tester, '香港 01 | 高级专线 0.5倍流媒体解锁', width: width);
        expect(second, '…流媒体解锁', reason: '宽 $width');
        expect(cut(tester, second), isFalse);
      }
    });

    testWidgets('第二行省略时不从数字中间切开：省略在哪一位都一样，倍率单位跟着数字走', (tester) async {
      for (final unit in ['x', 'X', '×', '倍']) {
        // 从只放得下后面的字，到整个数字都放得下
        for (var width = 120.0; width <= 180; width += 2) {
          final [_, second] = await lines(tester, '香港 01 | 高级专线 10.25$unit流媒体解锁', width: width);
          expect(cut(tester, second), isFalse);
          if (second.contains('10.25$unit')) continue;
          expect(second, isNot(contains(RegExp(r'[\d.xX×倍]'))), reason: '宽 $width');
        }
      }
    });

    testWidgets('第二行省略处的数字整个放得下：保留', (tester) async {
      for (final (name, end) in [
        ('美国 05 | 高级专线流媒体解锁节点_0.5x', '_0.5x'),
        ('美国 05 | 高级专线 流媒体解锁 01 2x', '…01 2x'),
        ('美国 05 | Premium_Hysteria2_Premium 2x', '…2_Premium 2x'),
      ]) {
        final [_, second] = await lines(tester, name);
        expect(second, startsWith('…'));
        expect(second, endsWith(end));
        expect(cut(tester, second), isFalse);
      }
    });

    testWidgets('第二行只有一个放不下的数字：写「…」', (tester) async {
      expect(await lines(tester, '香港 | 11111111111111111111111x'), ['香港', '…']);
    });

    testWidgets('放得下的短名字：只有第一行', (tester) async {
      expect(await lines(tester, '香港 01 2x'), ['香港 01 2x']);
    });

    testWidgets('选中前后在同一个地方换行', (tester) async {
      final before = await lines(tester, '香港 高级专线 流媒体 01 2x');
      expect(await lines(tester, '香港 高级专线 流媒体 01 2x', selected: true), before);
      for (final line in before) {
        expect(cut(tester, line), isFalse, reason: line);
      }
    });

    testWidgets('测速前后（没测过、两位数到四位数、超时）两行的字都不变', (tester) async {
      for (final name in ['香港 高级专线 流媒体解锁 01 2x', '美国 05 | 高级专线 流媒体 IEPL 2x']) {
        final before = await lines(tester, name, delay: 0, tested: false);
        for (final delay in [83, 186, 1234, 0]) {
          expect(await lines(tester, name, delay: delay), before, reason: '$name · $delay');
          for (final line in before) {
            expect(cut(tester, line), isFalse, reason: '延迟 $delay 时「$line」被截掉');
          }
        }
      }
    });

    testWidgets('四位数延迟：第二行正好写满时，末尾的倍率不被截掉', (tester) async {
      const name = '🇭🇰 HK_IEPL_Premium_Hysteria2_01_0.5x';
      // 两个宽度都让第二行离写满不到半个像素
      for (final (textScale, width) in [(1.0, 142.0), (1.05, 144.0)]) {
        final before = await lines(tester, name, delay: 88, width: width, textScale: textScale);
        final [first, second] = await lines(tester, name, delay: 8888, width: width, textScale: textScale);
        expect([first, second], before);
        expect(second, endsWith('0.5x'));
        expect(cut(tester, first), isFalse);
        expect(cut(tester, second), isFalse, reason: '字号 $textScale，四位数延迟时「$second」被截掉');
      }
    });

    testWidgets('系统开了粗体：第二行按粗体量，末尾的倍率不被截掉', (tester) async {
      // 不开粗体时放得下的字，开了粗体就放不下。先画不开粗体的：量过的结果不能留给粗体用
      const name = '美国 05 | Hysteria2_Premium 2x';
      expect(await lines(tester, name), ['美国 05', '…2_Premium 2x']);
      final [first, second] = await lines(tester, name, boldText: true);
      expect(cut(tester, first), isFalse);
      expect(cut(tester, second), isFalse, reason: '开了粗体时「$second」被截掉');
      expect(second, endsWith('2x'));
    });

    testWidgets('在空格处断开会让第二行放不下时：放满第一行，不省略', (tester) async {
      final [first, second] = await lines(tester, '香港 01 高级 流媒体解锁节点 01 2x');
      expect('$first$second', '香港 01 高级 流媒体解锁节点 01 2x');
      expect(second, isNot(startsWith('…')));
    });

    testWidgets('英文名在空格处换行会让第二行放不下时：也放满第一行', (tester) async {
      final [first, second] = await lines(tester, 'Singapore 01 Streaming Premium 2x');
      expect('$first$second', 'Singapore 01 Streaming Premium 2x');
      expect(cut(tester, first), isFalse);
      expect(cut(tester, second), isFalse);
    });

    testWidgets('放满第一行也写不全时：在空格处断开，不切断英文词', (tester) async {
      expect(
        await lines(tester, '🇩🇪 德国 法兰克福 Premium 专线 原生 IP 流媒体 7 1.5x'),
        ['🇩🇪 德国 法兰克福', '…流媒体 7 1.5x'],
      );
    });

    testWidgets('放满第一行也写不全的中文长名字：第一行不在前面的空格处断开，不空出一半', (tester) async {
      final [first, second] = await lines(tester, '美国 洛杉矶 高级专线流媒体解锁节点原生 05 2x');
      expect(first, '美国 洛杉矶 高级专线');
      expect(second, startsWith('…'));
      expect(second, endsWith('05 2x'));
    });

    testWidgets('在连字符后面断开就写得全时：不从词中间切开', (tester) async {
      expect(await lines(tester, 'Singapore IEPL-Premium-01 2x'), ['Singapore IEPL-', 'Premium-01 2x']);
    });

    testWidgets('放满一行时不从数字中间切开：「0.5x」不能写成「0.」和「5x」', (tester) async {
      for (final (name, end) in [
        ('🇭🇰 HongKong_IEPL_0.5x', '0.5x'),
        ('🇭🇰 HongKong_IEPL_A0.5x', '0.5x'),
        ('HongKong_IEPL_01_1.5x', '1.5x'),
        ('HongKong_IEPL_01_A1.5x', '1.5x'),
      ]) {
        final [first, second] = await lines(tester, name);
        expect('$first$second', name);
        expect(second, endsWith(end), reason: '$first / $second');
      }
    });

    testWidgets('没测速时，落点能用的宽度不因为给延迟留位置而变窄', (tester) async {
      final [_, second] = await lines(tester, '自动', via: '美国 洛杉矶 高级 05', delay: 0, tested: false);
      expect(second, '→ 美国 洛杉矶 高级 05');
      expect(cut(tester, second), isFalse);
    });

    testWidgets('英文界面：测速超时（Timeout）前后，两行的字都不变', (tester) async {
      const name = '美国 05 | 高级专线 流媒体 IEPL 2x';
      // 这个宽度下，只按四位数延迟留位置时「…流媒体 IEPL 2x」正好放得下，写出 Timeout 就会被截掉
      final before = await lines(tester, name, delay: 0, tested: false, locale: const Locale('en'), width: 155);
      expect(await lines(tester, name, delay: 0, locale: const Locale('en'), width: 155), before);
      for (final line in before) {
        expect(cut(tester, line), isFalse, reason: '超时时「$line」被截掉');
      }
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

  group('手机上一块里的对齐', () {
    double baseline(WidgetTester tester, Finder text) {
      final box = tester.renderObject<RenderBox>(text);
      return box.localToGlobal(Offset(0, box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!)).dy;
    }

    testWidgets('双列第二行：左边的说明和右边的延迟在同一条基线上；换成「超时」「--」说明不动', (tester) async {
      Future<double> note({required int delay, required bool tested, required Finder latency}) async {
        await pump(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 180,
              child: ProxyTile(name: '香港 | IEPL', delay: delay, tested: tested, radius: r, compact: true, showSuffix: true),
            ),
          ),
        );
        final y = baseline(tester, find.text('IEPL'));
        final rich = find.descendant(of: latency, matching: find.byType(RichText));
        expect(baseline(tester, rich.evaluate().isEmpty ? latency : rich.first), closeTo(y, 0.01));
        return y;
      }

      final latency = find.byType(LatencyText);
      final number = await note(delay: 83, tested: true, latency: latency);
      expect(await note(delay: 0, tested: true, latency: latency), number);
      expect(await note(delay: 0, tested: false, latency: latency), number);
    });

    testWidgets('单列：名字离左边 18，和别的页的拼块一样', (tester) async {
      await pump(tester, const ProxyTile(name: '香港 01', delay: 83, tested: true, radius: r));
      expect(tester.getRect(find.text('香港 01')).left - tester.getRect(find.byType(ProxyTile)).left, 18);
    });
  });
}
