import 'dart:io';
import 'dart:typed_data';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 读 ttf 的 cmap，取出里面有的码位（只认格式 4 和 12，图标字体用的就是这两种）。
Set<int> codepointsOf(String path) {
  final data = ByteData.sublistView(File(path).readAsBytesSync());
  final tables = data.getUint16(4);
  var cmap = -1;
  for (var i = 0; i < tables; i++) {
    final at = 12 + i * 16;
    final tag = String.fromCharCodes([for (var k = 0; k < 4; k++) data.getUint8(at + k)]);
    if (tag == 'cmap') cmap = data.getUint32(at + 8);
  }
  expect(cmap, greaterThan(0), reason: '$path 里没有 cmap');
  final found = <int>{};
  final subtables = data.getUint16(cmap + 2);
  for (var i = 0; i < subtables; i++) {
    final at = cmap + data.getUint32(cmap + 4 + i * 8 + 4);
    final format = data.getUint16(at);
    if (format == 4) {
      final segments = data.getUint16(at + 6) ~/ 2;
      final ends = at + 14, starts = ends + segments * 2 + 2;
      for (var s = 0; s < segments; s++) {
        final end = data.getUint16(ends + s * 2), start = data.getUint16(starts + s * 2);
        if (end == 0xffff) continue;
        for (var c = start; c <= end; c++) {
          found.add(c);
        }
      }
    } else if (format == 12) {
      final groups = data.getUint32(at + 12);
      for (var g = 0; g < groups; g++) {
        final start = data.getUint32(at + 16 + g * 12), end = data.getUint32(at + 20 + g * 12);
        for (var c = start; c <= end; c++) {
          found.add(c);
        }
      }
    }
  }
  return found;
}

void main() {
  group('图标字体', () {
    // 从 cs_icons.dart 的源码里读码位：新加的图标不用再到这里登记一遍，漏不掉
    final source = File('lib/src/theme/cs_icons.dart').readAsStringSync();
    final filledAt = source.indexOf('class CsIconsFilled');
    Set<int> declared(String part) => {
      for (final m in RegExp(r'IconData\(0x([0-9a-fA-F]+)').allMatches(part)) int.parse(m.group(1)!, radix: 16),
    };

    test('「粘贴」的图标是 content_paste（0xe14f），线框和实心两份字体里都有', () {
      expect(CsIcons.contentPaste.codePoint, 0xe14f);
      expect(codepointsOf('assets/fonts/CsSymbols-Outline.ttf'), contains(0xe14f));
      expect(codepointsOf('assets/fonts/CsSymbols-Filled.ttf'), contains(0xe14f));
    });

    test('cs_icons.dart 里写的每个码位，字体里都有（加了图标忘了重新裁剪字体会在这里失败）', () {
      expect(filledAt, greaterThan(0));
      final outline = declared(source.substring(0, filledAt)), filled = declared(source.substring(filledAt));
      expect(outline.length, greaterThanOrEqualTo(36));
      expect(filled.length, 5);
      final inOutline = codepointsOf('assets/fonts/CsSymbols-Outline.ttf').where((c) => c >= 0xe000).toSet();
      final inFilled = codepointsOf('assets/fonts/CsSymbols-Filled.ttf').where((c) => c >= 0xe000).toSet();
      expect(inOutline.containsAll(outline), isTrue, reason: '线框字体里缺 ${outline.difference(inOutline)}');
      expect(inFilled.containsAll(filled), isTrue, reason: '实心字体里缺 ${filled.difference(inFilled)}');
      // 两份字体是同一份清单裁出来的：一共 41 个码位
      expect(inOutline.length, 41);
      expect(inFilled, inOutline);
      // 其中这 5 个裁剪时带了进来，Dart 里没有引用（说明文字里也是这么写的）
      final unused = inOutline.difference({...outline, ...filled});
      expect(unused, {0xe162, 0xe164, 0xe8e9, 0xe9b0, 0xebb6});
      for (final doc in ['pubspec.yaml', 'assets/fonts/README.md']) {
        expect(File(doc).readAsStringSync(), contains('41 个码位'), reason: doc);
      }
      final readme = File('assets/fonts/README.md').readAsStringSync();
      for (final c in unused) {
        expect(readme, contains('0x${c.toRadixString(16)}'));
      }
    });
  });

  group('输入的内容像不像订阅链接', () {
    test('http、https、file 开头的算；忽略两头的空白和大小写', () {
      for (final ok in ['https://a.example/sub', 'http://1.2.3.4/x', 'file:///sdcard/a.yaml', '  HTTPS://A.EXAMPLE/sub  ']) {
        expect(looksLikeSubscriptionLink(ok), isTrue, reason: ok);
      }
    });

    test('空的不提示；正在敲开头那几个字母时不提示（还没敲完）', () {
      for (final ok in ['', '   ', 'h', 'htt', 'https', 'https:/', 'fil', 'FILE:/']) {
        expect(looksLikeSubscriptionLink(ok), isTrue, reason: '「$ok」不该被提示');
      }
    });

    test('带账号密码的链接敲到一半时不提示（密码这时会被当成端口，解析不了）', () {
      const whole = 'https://user:pass@example.com/sub';
      for (var i = 1; i <= whole.length; i++) {
        expect(looksLikeSubscriptionLink(whole.substring(0, i)), isTrue, reason: whole.substring(0, i));
      }
    });

    test('Windows 盘符路径和 UNC 路径算（保存时按本地文件处理）；正在敲盘符时不提示', () {
      for (final ok in [r'C:\Users\a\sub.yaml', 'd:/subs/a.yaml', r'\\nas\share\a.yaml', 'C', 'C:', r'\']) {
        expect(looksLikeSubscriptionLink(ok), isTrue, reason: ok);
      }
      // 盘符后面不是斜杠的不算
      expect(looksLikeSubscriptionLink('C:abc'), isFalse);
    });

    test('别的都不像：一段说明文字、别的协议、少了协议的网址', () {
      for (final bad in ['你的订阅已复制', 'vmess://abcdef', 'a.example/sub', 'ss://xx', 'hello https://a.example']) {
        expect(looksLikeSubscriptionLink(bad), isFalse, reason: bad);
      }
    });
  });

  group('订阅更新失败的下一步', () {
    final zh = lookupS(const Locale('zh'));

    test('证书问题：去这个订阅的证书设置（它自己的「允许不安全连接」），不是去全局设置', () {
      expect(syncFailureActionFor(SyncFailure.certificate), SyncFailureAction.certificate);
      expect(syncFailureActionLabel(zh, SyncFailureAction.certificate), zh.syncActionCertificate);
      // 和链接失效的「编辑」不是同一个词：去的是同一页，要做的事不同
      expect(zh.syncActionCertificate, isNot(zh.syncActionEdit));
    });
  });

  test('「上次更新」到分钟：不写秒', () {
    final at = DateTime(2026, 11, 18, 6, 30, 39);
    expect(at.formatToMinute(), '2026-11-18 06:30');
    // 共用的格式不动（TV、桌面还在用）
    expect(at.formatDateTime(), '2026-11-18 06:30:39');
  });

  group('横着滚的一排，两头渐隐', () {
    Future<ScrollController> pump(WidgetTester tester, {required double content}) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 48,
                child: EdgeFade(
                  child: SingleChildScrollView(
                    controller: controller,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: content, height: 48),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return controller;
    }

    // 两头各自淡不淡：淡的那一头遮罩的颜色是透明
    (bool start, bool end) faded(WidgetTester tester) {
      final state = tester.state<EdgeFadeState>(find.byType(EdgeFade));
      return (state.fadeStart, state.fadeEnd);
    }

    testWidgets('内容比这一排宽：右边渐隐（还能往右滚），左边不淡；滚到头换成左边淡', (tester) async {
      final controller = await pump(tester, content: 900);
      expect(faded(tester), (false, true));
      controller.jumpTo(200);
      await tester.pump();
      await tester.pump();
      expect(faded(tester), (true, true));
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(faded(tester), (true, false));
    });

    testWidgets('内容放得下：两头都不淡，也不加遮罩', (tester) async {
      await pump(tester, content: 200);
      expect(faded(tester), (false, false));
      expect(find.descendant(of: find.byType(EdgeFade), matching: find.byType(ShaderMask)), findsNothing);
    });

    testWidgets('滚动途中「能不能滚」没变：遮罩那一层不重建（不是每滚一下就重建一次）', (tester) async {
      final controller = await pump(tester, content: 900);
      controller.jumpTo(100);
      await tester.pump();
      await tester.pump(); // 「左边也能滚了」这一次重建落在下一帧
      expect(faded(tester), (true, true));
      // 重建一次就会换一个新的 ShaderMask 配置：同一个对象说明没有重建过
      final mask = find.descendant(of: find.byType(EdgeFade), matching: find.byType(ShaderMask));
      final before = tester.widget(mask);
      for (var x = 110.0; x < 400; x += 10) {
        controller.jumpTo(x);
        await tester.pump();
        await tester.pump();
      }
      expect(faded(tester), (true, true));
      expect(tester.widget(mask), same(before));
      expect(controller.offset, 390);
    });
  });

  testWidgets('关掉自己这一页：上面还盖着别的（对话框）时，连它一起关，不是只关最上面那个', (tester) async {
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  pageContext = context;
                  return const Scaffold(body: Text('page'));
                },
              ),
            ),
            child: const Text('base'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('base'));
    await tester.pumpAndSettle();
    showDialog<void>(context: pageContext, builder: (_) => const Text('on top'));
    await tester.pumpAndSettle();
    expect(find.text('on top'), findsOneWidget);
    closeOwnRoute(pageContext);
    await tester.pumpAndSettle();
    expect(find.text('on top'), findsNothing);
    expect(find.text('page'), findsNothing);
    expect(find.text('base'), findsOneWidget);

    // 上面没有东西时就是普通的返回
    await tester.tap(find.text('base'));
    await tester.pumpAndSettle();
    closeOwnRoute(pageContext);
    await tester.pumpAndSettle();
    expect(find.text('page'), findsNothing);
    expect(find.text('base'), findsOneWidget);
  });

  testWidgets('关掉自己这一页：上面盖的是另一页（不是这一页弹出的面板）时不动它，这一页先留着，返回 false', (tester) async {
    late BuildContext pageContext;
    Route<void> page(String name, {bool capture = false}) => MaterialPageRoute<void>(
      builder: (context) {
        if (capture) pageContext = context;
        return Scaffold(body: Text(name));
      },
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('base'))));
    nav.currentState!.push(page('own', capture: true));
    await tester.pumpAndSettle();
    nav.currentState!.push(page('later'));
    await tester.pumpAndSettle();

    expect(closeOwnRoute(pageContext), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('later'), findsOneWidget, reason: '后打开的那一页不能被连带关掉');

    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('own'), findsOneWidget);
    expect(closeOwnRoute(pageContext), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
  });

  testWidgets('关掉自己这一页：这一页已经在退出了（人按了返回、或者已经关过一次），不再往下多关一页', (tester) async {
    late BuildContext pageContext;
    Route<void> page(String name, {bool capture = false}) => MaterialPageRoute<void>(
      builder: (context) {
        if (capture) pageContext = context;
        return Scaffold(body: Text(name));
      },
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('base'))));
    nav.currentState!.push(page('middle'));
    await tester.pumpAndSettle();
    nav.currentState!.push(page('top', capture: true));
    await tester.pumpAndSettle();

    // 最上面这一页开始退出（动画还没走完，它的 context 还在）
    nav.currentState!.pop();
    await tester.pump(const Duration(milliseconds: 50));
    closeOwnRoute(pageContext);
    await tester.pumpAndSettle();
    expect(find.text('middle'), findsOneWidget, reason: '下面那一页不能被连带关掉');
  });

  testWidgets('确认面板：标题很长、字号很大、横屏时，两颗键仍在屏幕里能点（上面的文字自己滚动）', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
        home: Builder(
          builder: (context) {
            pageContext = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    final long = 'Long subscription name ' * 20;
    showConfirmSheet(pageContext, title: long, message: long, confirmLabel: 'Delete', destructive: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final ok = tester.getRect(find.byKey(const ValueKey('confirm-ok')));
    expect(ok.bottom, lessThanOrEqualTo(360));
    expect(ok.top, greaterThanOrEqualTo(0));
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-ok')), findsNothing);
  });

  testWidgets('确认面板的两颗键可以各自起名（「继续编辑」「放弃」）', (tester) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answer = await showConfirmSheet(
                context,
                title: '放弃修改？',
                confirmLabel: '放弃',
                cancelLabel: '继续编辑',
                destructive: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('继续编辑'), findsOneWidget);
    expect(find.text('放弃'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });
}
