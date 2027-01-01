import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上各页共用的一张尺寸表：读数 28、切换胶囊 32、按钮和输入框 36、主页的「连接」40，
/// 列表行 40。默认字号下（系统 100%，桌面的字号比例 [kDesktopTextScale]）正好是这些整数。
void main() {
  Future<void> on(TargetPlatform platform, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pump(WidgetTester tester, Widget child, {double system = 1}) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(system * kDesktopTextScale)),
          child: Scaffold(
            body: Align(alignment: Alignment.topLeft, child: SizedBox(width: 600, child: child)),
          ),
        ),
      ),
    ),
  );

  test('一张表：三个平台现在取同样的数', () {
    for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
      final m = PointerMetrics.of(platform);
      expect((m.readout, m.segment, m.control, m.primary), (28, 32, 36, 40), reason: '$platform');
      expect((m.row, m.gap, m.nav, m.navGap), (40, 2, 46, 4), reason: '$platform');
    }
    // 内容面里的左边：块 14，块里的字和不在块里的字都是 24
    expect(DesktopLook.blockEdge + DesktopLook.textIndent, DesktopLook.textEdge);
  });

  testWidgets('表里的高度在默认字号下原样是这些整数；字号再调大时按比例长高，仍是整数', (tester) async {
    for (final (system, want) in [(1.0, 36.0), (0.9, 36.0), (1.25, 45.0), (3.0, 52.0)]) {
      late double got;
      await pump(
        tester,
        Builder(
          builder: (context) {
            got = deskExtent(context, 36);
            return const SizedBox();
          },
        ),
        system: system,
      );
      expect(got, want, reason: '系统字号 $system');
    }
  });

  testWidgets('读数 28，行尾的动作和标题栏的按钮 36，搜索框 36，主按钮 40', (tester) async {
    await on(TargetPlatform.windows, () async {
      final search = TextEditingController();
      addTearDown(search.dispose);
      Widget capsule(CapsuleSize size) => Align(
        alignment: Alignment.centerLeft,
        child: Capsule(
          bodyKey: ValueKey(size),
          size: size,
          color: Colors.black12,
          onTap: () {},
          child: CapsuleLabel('测速', size: size, color: Colors.black),
        ),
      );
      await pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final size in CapsuleSize.values) capsule(size),
            SearchBox(controller: search, hint: '搜索', onChanged: (_) {}, dense: true),
            IdleActionButton(label: '连接', onTap: () {}),
          ],
        ),
      );
      double height(Finder f) => tester.getSize(f).height;
      expect(height(find.byKey(const ValueKey(CapsuleSize.readout))), 28);
      expect(height(find.byKey(const ValueKey(CapsuleSize.action))), 36);
      expect(height(find.byKey(const ValueKey(CapsuleSize.header))), 36);
      expect(height(find.byType(SearchBox)), 36);
      expect(height(find.descendant(of: find.byType(IdleActionButton), matching: find.byType(InkWell))), 40);
    });
  });

  testWidgets('标题的字在 24，最右边的圆形按钮和胶囊的右边在内容的右边（14）', (tester) async {
    await on(TargetPlatform.windows, () async {
      Widget title(Widget action) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: DesktopLook.blockEdge - PageTitle.edgeInset),
        child: PageTitle(title: '节点', actions: [action]),
      );
      await pump(tester, title(RoundIconButton(icon: Icons.add, tooltip: '添加', onTap: () {})));
      expect(tester.getRect(find.text('节点')).left, DesktopLook.textEdge);
      final circle = find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Container));
      expect(tester.getSize(circle), const Size(36, 36));
      expect(tester.getRect(circle).right, 600 - DesktopLook.blockEdge);
      expect(tester.widget<Icon>(find.byType(Icon)).size, 20);
      expect(tester.getSize(find.byType(PageTitle)).height, 40);

      await pump(
        tester,
        title(
          Capsule(
            bodyKey: const ValueKey('body'),
            size: CapsuleSize.header,
            color: Colors.black12,
            onTap: () {},
            child: const Text('测速'),
          ),
        ),
      );
      expect(tester.getRect(find.byKey(const ValueKey('body'))).right, 600 - DesktopLook.blockEdge);
    });
  });

  testWidgets('搜索框：占位的字和填好的字同一个字号、同一个字距；占位用次要色，填好的用正文色；图标到字隔 8', (tester) async {
    await on(TargetPlatform.windows, () async {
      final search = TextEditingController();
      addTearDown(search.dispose);
      await pump(tester, SearchBox(controller: search, hint: '搜索节点', onChanged: (_) {}, dense: true));
      final tone = AppTone.of(tester.element(find.byType(SearchBox)));
      final box = tester.getRect(find.byType(SearchBox));
      final hint = tester.renderObject<RenderParagraph>(find.text('搜索节点')).text.style!;
      final hintLeft = tester.getRect(find.text('搜索节点')).left;
      expect(tester.getRect(find.byType(Icon)).left - box.left, DesktopLook.textIndent);
      expect(hintLeft - tester.getRect(find.byType(Icon)).right, 8);

      await tester.enterText(find.byType(TextField), '香港');
      await tester.pump();
      final typed = tester.widget<EditableText>(find.byType(EditableText)).style;
      expect((typed.fontSize, typed.letterSpacing, typed.fontWeight), (hint.fontSize, 0, hint.fontWeight));
      expect(hint.letterSpacing, 0);
      expect((typed.color, hint.color), (tone.ink, tone.mut));
    });
  });

  testWidgets('手机和平板不用这张表：读数 26、动作 32、标题栏 38，圆形按钮看得见 38', (tester) async {
    await on(TargetPlatform.android, () async {
      await pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final size in CapsuleSize.values)
              Capsule(
                bodyKey: ValueKey(size),
                size: size,
                grow: false,
                color: Colors.black12,
                onTap: () {},
                child: const Text('测速'),
              ),
            RoundIconButton(icon: Icons.add, tooltip: '添加', onTap: () {}),
          ],
        ),
      );
      for (final (size, height) in [(CapsuleSize.readout, 26), (CapsuleSize.action, 32), (CapsuleSize.header, 38)]) {
        expect(tester.getSize(find.byKey(ValueKey(size))).height, height);
      }
      final circle = find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Container));
      expect(tester.getSize(circle), const Size(38, 38));
    });
  });
}
