import 'dart:ui' as ui;

import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 深蓝滑动的中断、元素保持。
void main() {
  Widget list(String selected, {bool still = false, bool withIds = true, List<String> ids = const ['a', 'b', 'c']}) =>
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: SelectionSlide(
                  selectedId: selected,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final id in ids)
                        SelectionReveal(
                          key: ValueKey(id),
                          id: withIds ? id : null,
                          selected: id == selected,
                          builder: (context, on) => Tile(
                            radius: BorderRadius.zero,
                            minHeight: 50,
                            semanticLabel: 'item $id',
                            selected: on,
                            onTap: () {},
                            child: Text('$id${on ? ' 选中' : ''}'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  // 「选中」那一份露出来的范围；这一份不在树里时是 null
  Rect? shownOf(WidgetTester tester, String id) {
    final finder = find.ancestor(of: find.text('$id 选中'), matching: find.byType(ClipPath));
    if (finder.evaluate().isEmpty) return null;
    final clip = tester.widget<ClipPath>(finder.first);
    if (clip.clipper == null) return const Rect.fromLTWH(0, 0, 300, 50);
    return clip.clipper!.getClip(const Size(300, 50)).getBounds();
  }

  testWidgets('滑动路径上：键盘焦点留在原来那一块，读屏节点编号不变', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(list('a'));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    final ids = {for (final id in ['a', 'b', 'c']) id: tester.getSemantics(find.bySemanticsLabel('item $id')).id};

    await tester.pumpWidget(list('c'));
    Future<void> check() async {
      expect(FocusManager.instance.primaryFocus, same(focused));
      for (final id in ['a', 'b', 'c']) {
        expect(find.bySemanticsLabel('item $id'), findsOneWidget);
        expect(tester.getSemantics(find.bySemanticsLabel('item $id')).id, ids[id]);
      }
    }

    await check();
    await tester.pump();
    await check();
    await tester.pump(const Duration(milliseconds: 100));
    await check();
    await tester.pumpAndSettle();
    await check();
    handle.dispose();
  });

  testWidgets('滑到一半换到一个不在屏幕上的项：没选中的项不会整块变成深蓝', (tester) async {
    await tester.pumpWidget(list('a'));
    await tester.pumpWidget(list('c'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(list('不在屏幕上'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    // a、b 现在都没选中，也不在任何深蓝的路上：不该有露出来的「选中」那一份
    for (final id in ['a', 'b']) {
      final shown = shownOf(tester, id);
      expect(shown == null || shown.isEmpty, isTrue, reason: '$id 露出了 $shown');
    }
    // c 刚取消选中：在原地铺开回去，露出来的「选中」部分不是整块以外的东西
    await tester.pumpAndSettle();
    for (final id in ['a', 'b', 'c']) {
      expect(find.text('$id 选中'), findsNothing);
    }
  });

  testWidgets('滑到一半再换一项：深蓝从此刻的位置接着走，不跳回出发的那一项', (tester) async {
    await tester.pumpWidget(list('a'));
    await tester.pumpWidget(list('c'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final before = shownOf(tester, 'a')!.top; // 深蓝的上边在 a 的坐标里
    await tester.pumpWidget(list('b'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(shownOf(tester, 'a')!.top, closeTo(before, 2));
    await tester.pumpAndSettle();
    expect(find.text('b 选中'), findsOneWidget);
    expect(find.text('a 选中'), findsNothing);
    expect(find.text('c 选中'), findsNothing);
  });

  testWidgets('在 SelectionSlide 里没给 id 的项：不等别人，自己原地铺开，不会卡在旧样子上', (tester) async {
    await tester.pumpWidget(list('a', withIds: false));
    await tester.pumpWidget(list('c', withIds: false));
    await tester.pumpAndSettle();
    expect(find.text('c 选中'), findsOneWidget);
    expect(find.text('c'), findsNothing);
    expect(find.text('a 选中'), findsNothing);
  });

  testWidgets('系统关了动画：直接到位，没有等着的帧', (tester) async {
    await tester.pumpWidget(list('a', still: true));
    await tester.pumpWidget(list('c', still: true));
    expect(find.text('c 选中'), findsOneWidget);
    expect(find.text('c'), findsNothing);
    expect(find.text('a 选中'), findsNothing);
  });

  testWidgets('两种样子高度不同：过渡期间这一项的高度由真的那一份决定，另一份铺满它', (tester) async {
    Widget one(bool selected) => MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: SelectionReveal(
              selected: selected,
              builder: (context, on) => SizedBox(height: on ? 60 : 44, child: Text(on ? '高的' : '矮的')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(one(false));
    await tester.pumpWidget(one(true));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getSize(find.byType(SelectionReveal)).height, 60);
    // 垫在下面的旧样子也铺满 60，不露出没有底色的缝
    expect(tester.getSize(find.ancestor(of: find.text('矮的'), matching: find.byType(ClipPath)).first).height, 60);
    await tester.pumpAndSettle();
  });

  testWidgets('SlideGrid 滑到一半再换一格：深蓝从此刻的位置接着走', (tester) async {
    Widget grid(int selected) => MaterialApp(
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
            itemBuilder: (context, i, selected) => Text('$i'),
          ),
        ),
      ),
    );
    // 深蓝是画出来的：位置从画它的那个对象上读
    double left() =>
        (tester.widget<CustomPaint>(find.byKey(const ValueKey('slide-grid-slab'))).painter! as SlideSlabPainter).shape().left +
        tester.getTopLeft(find.byType(SlideGrid)).dx;
    await tester.pumpWidget(grid(0));
    await tester.pumpWidget(grid(2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final before = left();
    await tester.pumpWidget(grid(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(left(), closeTo(before, 2));
    await tester.pumpAndSettle();
    expect(left(), closeTo(tester.getRect(find.text('1')).center.dx - 50, 60));
  });

  testWidgets('半透明的选中块换成着色来画（连上、断开的途中），和直接用这个颜色画一样浓', (tester) async {
    const color = Color(0xB8FFFFFF), line = Color(0x80051A48);
    ui.Shader flat(Color c) => LinearGradient(colors: [c, c]).createShader(const Rect.fromLTWH(0, 0, 20, 20));
    Future<List<int>> draw(ui.Shader? Function({required bool line})? shader) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(const Color(0xFF808080), BlendMode.src);
      SlideSlabPainter(
        const AlwaysStoppedAnimation(1),
        () => RRect.fromLTRBR(0, 0, 20, 20, Radius.zero),
        color,
        line: line,
        shader: shader,
      ).paint(canvas, const Size(20, 20));
      final image = await recorder.endRecording().toImage(20, 20);
      final data = (await image.toByteData())!;
      int at(int x, int y) => data.getUint8((y * 20 + x) * 4);
      return [at(10, 10), at(0, 10)];
    }

    await tester.runAsync(() async {
      final plain = await draw(null);
      final shaded = await draw(({required bool line}) => flat(line ? const Color(0x80051A48) : color));
      for (var i = 0; i < 2; i++) {
        expect(shaded[i], closeTo(plain[i], 2), reason: i == 0 ? '填充' : '细边');
      }
    });
  });

  testWidgets('标签条打开的第一帧：选中的那一项已经有深蓝底，不会浅字压在浅底上', (tester) async {
    Widget strip() => MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: SlideStrip(
          count: 2,
          selected: 0,
          onSelect: (_) {},
          itemBuilder: (_, i, _) => Padding(padding: const EdgeInsets.all(10), child: Text('t$i')),
        ),
      ),
    );
    final blue = AppTone.resolve(Brightness.light, connected: false).sel;
    Finder under(String text) => find.ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is ShapeDecoration && (w.decoration as ShapeDecoration).color == blue,
      ),
    );
    await tester.pumpWidget(strip());
    expect(under('t0'), findsOneWidget);
    expect(under('t1'), findsNothing);
    await tester.pump();
    // 量到位置以后换成会滑动的那一块，不叠两层
    expect(under('t0'), findsNothing);
    expect(find.byKey(const ValueKey('slide-capsule')), findsOneWidget);
  });
}
