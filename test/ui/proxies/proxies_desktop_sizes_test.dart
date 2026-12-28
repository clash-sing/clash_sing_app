import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 默认窗口（内容面 624 宽、桌面的默认字号）下，节点页各处落在尺寸表的位置上。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });

  const width = 624.0;
  const right = width - DesktopLook.blockEdge;

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(width, 668), Widget page = const ProxiesPageMobile()}) =>
      ProxiesScrollRig().open(
        tester,
        {
          'proxy': [('自动选择', 40), ('🇯🇵 日本 01', 40), ('node-c', 0)],
          '自动选择': [('🇯🇵 日本 01', 40)],
        },
        size: size,
        textScale: kDesktopTextScale,
        page: page,
      );

  Rect text(WidgetTester tester, String s) => tester.getRect(find.text(s, findRichText: true).last);

  testWidgets('一行 40 高、隔 2；代理组的方块和国旗在一样宽的一格里，名字从同一条线开始', (tester) async {
    await run(tester, () async {
      await open(tester);
      final rows = [for (final e in find.byType(ProxyTile).evaluate()) tester.getRect(find.byWidget(e.widget))];
      expect(rows.first.height, 40);
      expect(rows[1].top - rows[0].top, 42);
      expect(rows.first.left, DesktopLook.blockEdge);

      double nameLeft(String tile, String name) => tester
          .getRect(
            find.descendant(
              of: find.byWidgetPredicate((w) => w is ProxyTile && w.name == tile),
              matching: find.textContaining(name, findRichText: true),
            ).first,
          )
          .left;
      // 块里的字 24，加一格 24，再隔 8
      expect(nameLeft('自动选择', '自动选择'), 56);
      expect(nameLeft('🇯🇵 日本 01', '日本 01'), 56);
      // 没有国旗的节点名字直接从 24 起
      expect(nameLeft('node-c', 'node-c'), DesktopLook.textEdge);
    });
  });

  testWidgets('代理组标签 32 高，字左右各空 14，第一个从 14 起', (tester) async {
    await run(tester, () async {
      await open(tester);
      final strip = find.byType(SlideStrip);
      expect(tester.getTopLeft(strip).dx, DesktopLook.blockEdge);
      final label = tester.getRect(find.descendant(of: strip, matching: find.text('proxy')));
      expect(label.left, DesktopLook.blockEdge + 14);
      expect(tester.getSize(find.descendant(of: strip, matching: find.byType(SegmentCell)).first).height, 32);
    });
  });

  testWidgets('排序、视图：名称是次要色的常规字，现在的值加粗；右边的箭头看得见的边到 24', (tester) async {
    await run(tester, () async {
      await open(tester);
      final view = find.byKey(const ValueKey('proxies-view-inline'));
      final spans = <(String, FontWeight?, Color?)>[];
      for (final p in tester.renderObjectList<RenderParagraph>(find.descendant(of: view, matching: find.byType(RichText)))) {
        void visit(InlineSpan s, TextStyle style) {
          if (s is! TextSpan) return;
          final own = style.merge(s.style);
          if ((s.text ?? '').isNotEmpty) spans.add((s.text!, own.fontWeight, own.color));
          for (final c in s.children ?? const <InlineSpan>[]) {
            visit(c, own);
          }
        }

        visit(p.text, const TextStyle());
      }
      final name = spans.firstWhere((s) => s.$1.contains('视图'));
      final value = spans.firstWhere((s) => s.$1.contains('列') || s.$1.contains('表'));
      expect(name.$1.contains(value.$1), isFalse, reason: '名称和值是两段');
      expect(name.$2, FontWeight.w400);
      expect(value.$2, FontWeight.w700);
      expect(name.$3, isNot(value.$3));

      // expand_more 画出来的边比图标的框往里 4.5（18 号）
      final arrow = tester.getRect(find.descendant(of: view, matching: find.byType(Icon)));
      expect(arrow.right - 4.5, closeTo(width - DesktopLook.textEdge, 0.5));
      expect(tester.getRect(view).right, right);
    });
  });

  testWidgets('标题栏的「测速」：字的右边到 24', (tester) async {
    await run(tester, () async {
      await open(tester);
      expect(text(tester, '测速').right, closeTo(width - DesktopLook.textEdge, 1));
    });
  });

  testWidgets('主页里那一份：「全部节点」的箭头看得见的边到 24', (tester) async {
    await run(tester, () async {
      await open(tester, page: const ProxiesPageMobile(embedded: true, group: 'proxy'));
      final arrow = tester.getRect(
        find.descendant(of: find.byKey(const ValueKey('proxies-all-groups')), matching: find.byType(Icon)),
      );
      expect(arrow.right - 6, closeTo(width - DesktopLook.textEdge, 0.5));
    });
  });

  testWidgets('左边那一列代理组：一行 55 高，字缩进 10', (tester) async {
    await run(tester, () async {
      await open(tester, size: const Size(1200, 668));
      final rail = find.byKey(const ValueKey('proxies-group-rail'));
      final name = find.descendant(of: rail, matching: find.text('proxy'));
      final tile = find.ancestor(of: name, matching: find.byType(Tile)).first;
      expect(tester.getSize(tile).height, 55);
      expect(tester.getRect(name).left - tester.getRect(tile).left, DesktopLook.textIndent);
    });
  });

  testWidgets('搜索框从 14 起，360 宽、36 高，和日志页的在同一条线上', (tester) async {
    await run(tester, () async {
      // 测试字体比真的宽，右边的排序和视图多占地方：窗口放宽一些
      await open(tester, size: const Size(700, 668));
      expect(
        tester.getRect(find.byKey(const ValueKey('proxies-search'))),
        const Rect.fromLTWH(DesktopLook.blockEdge, 54, 360, 36),
      );
    });
  });
}
