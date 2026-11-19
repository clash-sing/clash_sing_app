import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 动效排查之后补的：几样东西要「一起动」。
void main() {
  group('Tile', () {
    BoxDecoration decorationOf(WidgetTester tester) =>
        tester
                .widget<DecoratedBox>(
                  find.descendant(of: find.byType(Tile), matching: find.byType(DecoratedBox)).first,
                )
                .decoration
            as BoxDecoration;

    testWidgets('连接 / 断开时整套配色 400ms 渐变：块的底色每一帧都等于当时主题里的块色，不落在后面', (tester) async {
      Widget app(bool connected) => MaterialApp(
        home: AnimatedTheme(
          data: appTheme(Brightness.light, connected: connected),
          duration: Motion.tone,
          child: const Scaffold(
            body: Tile(radius: BorderRadius.all(Radius.circular(8)), child: SizedBox(height: 20)),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      await tester.pumpWidget(app(true));
      final before = AppTone.resolve(Brightness.light, connected: false).card;
      final after = AppTone.resolve(Brightness.light, connected: true).card;
      expect(before, isNot(after));
      for (final ms in [100, 100, 100, 100]) {
        await tester.pump(Duration(milliseconds: ms));
        final now = AppTone.of(tester.element(find.byType(Tile))).card;
        expect(decorationOf(tester).color, now);
      }
      expect(decorationOf(tester).color, after);
    });

    testWidgets('圆角换了（拼块里位置变了）仍然是渐变过去', (tester) async {
      Widget app(double r) => MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Tile(radius: BorderRadius.all(Radius.circular(r)), child: const SizedBox(height: 20)),
        ),
      );
      await tester.pumpWidget(app(8));
      await tester.pumpWidget(app(28));
      await tester.pump(const Duration(milliseconds: 100));
      final mid = (decorationOf(tester).borderRadius! as BorderRadius).topLeft.x;
      expect(mid, greaterThan(8));
      expect(mid, lessThan(28));
      await tester.pumpAndSettle();
      expect((decorationOf(tester).borderRadius! as BorderRadius).topLeft.x, 28);
    });
  });

  group('PressScale', () {
    double scaleOf(WidgetTester tester) => tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    testWidgets('手指按下后开始拖（滚动列表）：不再缩着', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: PressScale(child: Container(width: 200, height: 60, color: Colors.blue))),
        ),
      );
      final gesture = await tester.startGesture(tester.getCenter(find.byType(PressScale)));
      await tester.pump();
      expect(scaleOf(tester), lessThan(1));
      await gesture.moveBy(const Offset(0, kTouchSlop + 2));
      await tester.pump();
      expect(scaleOf(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('手指只是轻微抖动：仍然缩着', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: PressScale(child: Container(width: 200, height: 60, color: Colors.blue))),
        ),
      );
      final gesture = await tester.startGesture(tester.getCenter(find.byType(PressScale)));
      await gesture.moveBy(const Offset(0, 3));
      await tester.pump();
      expect(scaleOf(tester), lessThan(1));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('Unfold', () {
    Widget app(bool open, {bool still = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Unfold(open: open, child: const SizedBox(height: 100, child: Text('里面的内容'))),
            ],
          ),
        ),
      ),
    );
    double height(WidgetTester tester) => tester.getSize(find.byType(Unfold)).height;

    testWidgets('收起：内容留到收完才撤掉，高度一路变小（不是内容先没了、再收高度）', (tester) async {
      await tester.pumpWidget(app(true));
      expect(height(tester), 100);
      await tester.pumpWidget(app(false));
      await tester.pump();
      expect(find.text('里面的内容'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 140));
      expect(find.text('里面的内容'), findsOneWidget);
      expect(height(tester), lessThan(100));
      expect(height(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(find.text('里面的内容'), findsNothing);
      expect(height(tester), 0);
    });

    testWidgets('展开：高度从 0 长到内容的高度；一开始没有内容时不占地方', (tester) async {
      await tester.pumpWidget(app(false));
      expect(find.text('里面的内容'), findsNothing);
      expect(height(tester), 0);
      await tester.pumpWidget(app(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(height(tester), greaterThan(0));
      expect(height(tester), lessThan(100));
      await tester.pumpAndSettle();
      expect(height(tester), 100);
    });

    testWidgets('系统关了动画：直接到位', (tester) async {
      await tester.pumpWidget(app(false, still: true));
      await tester.pumpWidget(app(true, still: true));
      await tester.pump();
      expect(height(tester), 100);
      await tester.pumpWidget(app(false, still: true));
      await tester.pump();
      expect(find.text('里面的内容'), findsNothing);
      expect(height(tester), 0);
    });
  });

  group('换选中项时图标和文字的颜色', () {
    // 深蓝滑过去要 320ms。图标和字一下子换成选中的颜色的话，深蓝还没到，
    // 浅色模式下是白图标压在浅底上
    Color iconColor(WidgetTester tester, IconData icon) => IconTheme.of(tester.element(find.byIcon(icon))).color!;

    testWidgets('SlideGrid：深蓝滑到哪里，哪里是选中的颜色（每一格备两份，没有中间色）', (tester) async {
      Widget app(int selected) => MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 304,
            child: SlideGrid(
              count: 3,
              columns: 3,
              itemHeight: 48,
              selected: selected,
              onSelect: (_) {},
              itemBuilder: (context, i, selected) => Icon([Icons.home, Icons.star, Icons.settings][i]),
            ),
          ),
        ),
      );
      final tone = AppTone.resolve(Brightness.light, connected: false);
      Set<Color> colors(IconData icon) =>
          tester.elementList(find.byIcon(icon)).map((e) => IconTheme.of(e).color!).toSet();
      await tester.pumpWidget(app(0));
      expect(colors(Icons.home), {tone.onSel});
      expect(colors(Icons.settings), {tone.mut});

      // 从第一格滑到第三格，中间那一格在路上
      await tester.pumpWidget(app(2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      for (final icon in [Icons.home, Icons.star, Icons.settings]) {
        expect(colors(icon), {tone.mut, tone.onSel}, reason: '$icon 应该有没选中、选中两份');
      }
      // 深蓝在两格之间
      // 深蓝是画出来的：位置从画它的那个对象上读
      final slab =
          (tester.widget<CustomPaint>(find.byKey(const ValueKey('slide-grid-slab'))).painter! as SlideSlabPainter)
              .shape()
              .outerRect
              .shift(tester.getTopLeft(find.byType(SlideGrid)));
      expect(slab.left, greaterThan(tester.getRect(find.byType(SlideGrid)).left));
      expect(slab.right, lessThan(tester.getRect(find.byType(SlideGrid)).right));
      // 选中的那一份只露出深蓝盖着的部分
      final clip = tester.widget<ClipPath>(
        find.descendant(of: find.byType(SlideGrid), matching: find.byType(ClipPath)),
      );
      final shown = clip.clipper!.getClip(tester.getSize(find.byType(SlideGrid))).getBounds();
      final origin = tester.getTopLeft(find.byType(SlideGrid));
      expect(shown.shift(origin).left, closeTo(slab.left, 0.01));
      expect(shown.shift(origin).right, closeTo(slab.right, 0.01));
      await tester.pumpAndSettle();
      expect(colors(Icons.settings), {tone.onSel});
      expect(colors(Icons.home), {tone.mut});
      expect(colors(Icons.star), {tone.mut});
    });

    testWidgets('SlideStrip（底部栏）：图标的颜色渐变过去', (tester) async {
      Widget app(int selected) => MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Center(
            child: SlideStrip(
              count: 2,
              selected: selected,
              onSelect: (_) {},
              itemBuilder: (context, i, selected) => Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(i == 0 ? Icons.home : Icons.settings),
              ),
            ),
          ),
        ),
      );
      final tone = AppTone.resolve(Brightness.light, connected: false);
      await tester.pumpWidget(app(0));
      await tester.pumpAndSettle();
      expect(iconColor(tester, Icons.settings), tone.mut);
      expect(IconTheme.of(tester.element(find.byIcon(Icons.settings))).size, 22);
      await tester.pumpWidget(app(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(iconColor(tester, Icons.settings), isNot(tone.onSel));
      expect(iconColor(tester, Icons.settings), isNot(tone.mut));
      await tester.pumpAndSettle();
      expect(iconColor(tester, Icons.settings), tone.onSel);
      expect(iconColor(tester, Icons.home), tone.mut);
    });

    testWidgets('主页展开的代理组：换组时深蓝滑过去，字没有中间色', (tester) async {
      const options = [GroupOption(tag: 'a', label: '甲组', current: '节点一'), GroupOption(tag: 'b', label: '乙组')];
      Widget app(int selected) => MaterialApp(
        theme: lightTheme,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: HomeGroupPicker(open: true, options: options, selected: selected, onSelect: (_) {}),
        ),
      );
      final tone = AppTone.resolve(Brightness.light, connected: false);
      NodeLabel label(String name) =>
          tester.widget<NodeLabel>(find.byWidgetPredicate((w) => w is NodeLabel && w.name == name));
      await tester.pumpWidget(app(0));
      await tester.pumpAndSettle();
      expect(label('甲组').color, tone.onSel);
      expect(label('乙组').color, tone.ink);
      // 深蓝滑过去。滑动期间路上的每一格各有没选中、选中两份，两份的字都是各自样子的
      // 颜色，没有中间色
      await tester.pumpWidget(app(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      List<NodeLabel> labels(String name) =>
          tester.widgetList<NodeLabel>(find.byWidgetPredicate((w) => w is NodeLabel && w.name == name)).toList();
      expect(labels('乙组').map((l) => l.color).toSet(), {tone.onSel, tone.ink});
      expect(labels('甲组').map((l) => l.color).toSet(), {tone.onSel, tone.ink});
      await tester.pumpAndSettle();
      expect(labels('乙组').single.color, tone.onSel);
      expect(labels('甲组').single.color, tone.ink);
      expect(labels('甲组').single.mutedColor, tone.mut);
    });
  });

  group('电源键', () {
    Widget app(ConnectionPhase phase, {required bool connected, Brightness brightness = Brightness.light}) => MaterialApp(
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      home: AnimatedTheme(
        data: appTheme(brightness, connected: connected),
        duration: Motion.tone,
        child: Scaffold(
          body: Center(child: PowerButton(phase: phase, onTap: () {})),
        ),
      ),
    );
    final fill = find.byKey(const ValueKey('power-fill'));
    BoxDecoration decoration(WidgetTester tester) => tester.widget<DecoratedBox>(fill).decoration as BoxDecoration;
    Color iconColor(WidgetTester tester) => tester.widget<Icon>(find.descendant(of: fill, matching: find.byType(Icon))).color!;

    testWidgets('连上时填充、描边、图标每一帧都等于当时主题里的颜色：和底部栏、底色一起到位，不拖到一秒以后', (tester) async {
      await tester.pumpWidget(app(ConnectionPhase.connecting, connected: false));
      await tester.pumpWidget(app(ConnectionPhase.connected, connected: true));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        final tone = AppTone.of(tester.element(fill));
        expect(decoration(tester).color, tone.power);
        expect((decoration(tester).border! as Border).top.color, tone.powerRing);
        expect(iconColor(tester), tone.onPower);
      }
      final end = AppTone.resolve(Brightness.light, connected: true);
      expect(decoration(tester).color, end.power);
      await tester.pumpAndSettle();
      // 连着时有一圈光晕
      expect(decoration(tester).boxShadow, isNotEmpty);
    });

    for (final brightness in Brightness.values) {
      for (final connected in [false, true]) {
        testWidgets('静止时的颜色（${brightness.name}，${connected ? '已连接' : '未连接'}）', (tester) async {
          await tester.pumpWidget(
            app(connected ? ConnectionPhase.connected : ConnectionPhase.idle, connected: connected, brightness: brightness),
          );
          await tester.pumpAndSettle();
          final tone = AppTone.resolve(brightness, connected: connected);
          expect(decoration(tester).color, tone.power);
          expect((decoration(tester).border! as Border).top.color, tone.powerRing);
          expect((decoration(tester).border! as Border).top.width, 2);
          expect(iconColor(tester), tone.onPower);
          final shadows = decoration(tester).boxShadow ?? const [];
          if (connected) {
            expect(shadows.single.color, tone.power.withValues(alpha: 0.5));
            expect(shadows.single.blurRadius, 16);
            expect(shadows.single.offset, const Offset(0, 6));
          } else {
            expect(shadows, isEmpty);
          }
        });
      }
    }

    testWidgets('失败：描边和图标变红', (tester) async {
      await tester.pumpWidget(app(ConnectionPhase.connecting, connected: false));
      await tester.pumpWidget(app(ConnectionPhase.failed, connected: false));
      await tester.pump(const Duration(milliseconds: 300));
      final tone = AppTone.resolve(Brightness.light, connected: false);
      expect((decoration(tester).border! as Border).top.color, tone.bad);
      expect(iconColor(tester), tone.bad);
      // 红色停一会儿再退回去
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pumpAndSettle();
      expect(iconColor(tester), tone.onPower);
    });
  });
}
