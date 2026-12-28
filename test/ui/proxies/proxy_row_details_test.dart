import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 鼠标操作的平台上节点行里的细处：国旗、方块、基线、代理组现在用的节点、右键菜单开着的那一行。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> open(WidgetTester tester, {double width = 624, Widget page = const ProxiesPageMobile()}) =>
      ProxiesScrollRig().open(
        tester,
        {
          'proxy': [('自动选择', 40), ('🇯🇵 日本 01', 40), ('node-c', 8)],
          '自动选择': [('🇯🇵 日本 01', 40)],
        },
        size: Size(width, 668),
        textScale: kDesktopTextScale,
        page: page,
      );

  Finder row(String name) => find.byWidgetPredicate((w) => w is ProxyTile && w.name == name);
  Finder inRow(String name, Finder what) => find.descendant(of: row(name), matching: what);

  testWidgets('国旗看得见的左边在 24，代理组的方块和国旗在同一条中线上', (tester) async {
    await run(tester, () async {
      await open(tester);
      // 旗图左边有一条透明的边，折算到这个字号
      final flag = tester.getRect(inRow('🇯🇵 日本 01', find.byType(FlagBadge)));
      final size = 17 * kDesktopTextScale;
      final left = flag.left + size * 5 / 109;
      expect(left, closeTo(DesktopLook.textEdge, 0.1));
      final square = tester.getRect(
        inRow('自动选择', find.byWidgetPredicate((w) => w is Container && w.constraints == BoxConstraints.tight(const Size(7, 7)))),
      );
      expect(square.center.dx, closeTo(left + size * 126 / 109 / 2, 0.1));
    });
  });

  testWidgets('一行里的名字、类型、延迟在同一条基线上，信号格的底也在', (tester) async {
    await run(tester, () async {
      await open(tester);
      double baseline(Finder f) {
        final box = tester.renderObject<RenderParagraph>(f);
        return box.localToGlobal(Offset(0, box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!)).dy;
      }

      final name = baseline(inRow('node-c', find.textContaining('node-c', findRichText: true)).first);
      final type = baseline(inRow('node-c', find.text('SOCKS', findRichText: true)).first);
      final latency = baseline(inRow('node-c', find.textContaining('8', findRichText: true)).first);
      expect(type, closeTo(name, 0.05));
      expect(latency, closeTo(name, 0.05));
      expect(tester.getRect(inRow('node-c', find.byType(LatencySignal))).bottom, closeTo(name, 0.05));
    });
  });

  testWidgets('代理组的类型那一栏写它现在用的节点，名字后面不再写一遍；鼠标停着看得到全名', (tester) async {
    await run(tester, () async {
      await open(tester);
      final now = inRow('自动选择', find.text('→ 日本 01', findRichText: true));
      expect(now, findsOneWidget);
      expect(
        tester.widget<FullTextTip>(find.ancestor(of: now, matching: find.byType(FullTextTip)).first).message,
        contains('日本 01'),
      );
      expect(inRow('自动选择', find.textContaining('→', findRichText: true)), findsOneWidget);
      // 节点照旧写协议
      expect(inRow('node-c', find.text('SOCKS', findRichText: true)), findsOneWidget);
    });
  });

  testWidgets('代理组还没有选中节点：那一栏空着', (tester) async {
    await run(tester, () async {
      await ProxiesScrollRig().open(
        tester,
        {
          'proxy': [('组 A', 0), ('node-c', 40)],
          '组 A': [('proxy', 0)],
        },
        size: const Size(624, 668),
        textScale: kDesktopTextScale,
      );
      expect(inRow('组 A', find.textContaining('→', findRichText: true)), findsNothing);
      expect(inRow('组 A', find.textContaining('选择', findRichText: true)), findsNothing);
    });
  });

  testWidgets('选中的行首没有竖条：底色和粗体的名字说明选中', (tester) async {
    await run(tester, () async {
      await open(tester);
      expect(find.byKey(const ValueKey('proxy-selected-mark')), findsNothing);
      final fill = inRow('自动选择', find.byType(DecoratedBox)).evaluate().map((e) => (e.widget as DecoratedBox).decoration);
      final tone = AppTone.of(tester.element(row('自动选择')));
      expect(fill.whereType<BoxDecoration>().map((d) => d.color), contains(DesktopLook.selectedFill(tone)));
    });
  });

  testWidgets('右键菜单开着时，那一行一直是鼠标停着的底色；关上以后收回', (tester) async {
    await run(tester, () async {
      await open(tester);
      final tone = AppTone.of(tester.element(row('node-c')));
      bool lit() => inRow('node-c', find.byType(DecoratedBox))
          .evaluate()
          .map((e) => (e.widget as DecoratedBox).decoration)
          .whereType<BoxDecoration>()
          .any((d) => d.color == DesktopLook.hover(tone));
      expect(lit(), isFalse);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
      await mouse.addPointer(location: tester.getCenter(row('node-c')));
      addTearDown(mouse.removePointer);
      await mouse.down(tester.getCenter(row('node-c')));
      await mouse.up();
      await tester.pumpAndSettle();
      await mouse.moveTo(const Offset(4, 660));
      await tester.pumpAndSettle();
      expect(find.text('复制名称'), findsOneWidget);
      expect(lit(), isTrue);
      await tester.tapAt(const Offset(4, 660));
      await tester.pumpAndSettle();
      expect(find.text('复制名称'), findsNothing);
      expect(lit(), isFalse);
    });
  });

  // 「|」后面那一截是区分两个组的：不写它，两行一模一样
  for (final width in [624.0, 420.0]) {
    testWidgets('$width 宽：名字只在「|」后面不同的两个代理组，分得开，也都看得到现在用的节点', (tester) async {
      await run(tester, () async {
        await ProxiesScrollRig().open(
          tester,
          {
            'proxy': [('香港 | 自动', 40), ('香港 | 手动', 40), ('node-c', 8)],
            '香港 | 自动': [('日本 01', 40)],
            '香港 | 手动': [('日本 01', 40)],
          },
          size: Size(width, 668),
          textScale: kDesktopTextScale,
        );
        for (final (group, tail) in [('香港 | 自动', '自动'), ('香港 | 手动', '手动')]) {
          expect(inRow(group, find.textContaining(tail, findRichText: true)), findsOneWidget, reason: group);
          expect(inRow(group, find.textContaining('→ 日本 01', findRichText: true)), findsOneWidget, reason: group);
        }
      });
    });
  }

  testWidgets('多列的格子：两个组的主名字一样时也写「|」后面那一截', (tester) async {
    await run(tester, () async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          locale: const Locale('zh'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const Scaffold(
            body: SizedBox(
              width: 260,
              child: ProxyTile(
                name: '香港 | 自动',
                delay: 40,
                tested: true,
                radius: BorderRadius.zero,
                compact: true,
                dense: true,
                isGroup: true,
                type: 'URLTest',
                landing: '日本 01',
                showSuffix: true,
              ),
            ),
          ),
        ),
      );
      expect(inRow('香港 | 自动', find.textContaining('自动', findRichText: true)), findsOneWidget);
      expect(inRow('香港 | 自动', find.textContaining('→ 日本 01', findRichText: true)), findsOneWidget);
    });
  });
}
