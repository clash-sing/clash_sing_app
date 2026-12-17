import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // 测试主题里没有色调表时，AppTone.of 取浅色、未连接的那一组
  final tone = AppTone.resolve(Brightness.light, connected: false);

  // Boilerplate：material_ui 的 MaterialApp + Scaffold，保证 Theme 可用
  // （TvCard 取的是 material_ui 的 Theme.of，须由同一库的 MaterialApp 提供主题）
  Future<void> pumpCard(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  /// 先画底色那一块，再在里面画焦点框（[color] 色的描边）
  PaintPattern focusRing(Color color) => paints
    ..rrect(style: PaintingStyle.fill)
    ..rrect(style: PaintingStyle.stroke, color: color, strokeWidth: TvStyle.focusRingWidth);

  /// 取出画出来的底色和焦点框
  (RRect? fill, RRect? ring, Color? fillColor) painted(WidgetTester tester) {
    RRect? fill, ring;
    Color? fillColor;
    expect(
      tester.renderObject(find.byType(TvCard)),
      paints
        ..something((method, args) {
          if (method == #drawRRect) {
            final paint = args[1] as Paint;
            if (paint.style == PaintingStyle.fill && fill == null) {
              fill = args[0] as RRect;
              fillColor = paint.color;
            }
            if (paint.style == PaintingStyle.stroke) ring = args[0] as RRect;
          }
          return ring != null;
        }),
    );
    return (fill, ring, fillColor);
  }

  testWidgets('TvCard 可获得焦点，聚焦后块里面出现正文色的焦点框，底色略深一点', (tester) async {
    // 提供 onActivate：卡片可聚焦性与 onActivate 联动（enabled 跟随回调非空），
    // 实际使用中可聚焦卡片必有激活回调
    await pumpCard(
      tester,
      TvCard(onActivate: () {}, child: const Text('卡片内容')),
    );

    // 初始无焦点：没有焦点框，底色是面板色
    expect(tester.renderObject(find.byType(TvCard)), isNot(focusRing(tone.ink)));
    expect(tester.renderObject(find.byType(TvCard)), paints..rrect(style: PaintingStyle.fill, color: tone.card));

    // tap 使其获得焦点（TvCard 内部点击即 requestFocus）
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('卡片内容'))).hasFocus,
      isTrue,
      reason: 'tap 后 TvCard 应持有焦点',
    );
    expect(tester.renderObject(find.byType(TvCard)), focusRing(tone.ink));
    expect(painted(tester).$3?.toARGB32(), tone.bar.toARGB32());
  });

  testWidgets('选中的块是深蓝底；它拿到焦点时深蓝底还在，焦点框换成深蓝上的字色', (tester) async {
    await pumpCard(
      tester,
      TvCard(selected: true, onActivate: () {}, child: const Text('卡片内容')),
    );
    final fill = paints..rrect(style: PaintingStyle.fill, color: tone.sel);
    expect(tester.renderObject(find.byType(TvCard)), fill);
    expect(tester.renderObject(find.byType(TvCard)), isNot(focusRing(tone.onSel)));

    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(tester.renderObject(find.byType(TvCard)), fill);
    expect(tester.renderObject(find.byType(TvCard)), focusRing(tone.onSel));
    // 描边往里收一圈，外面留一道深蓝：贴着边画的话，浅色的描边和外面浅色的底连成一片，
    // 看起来只是块小了一圈，认不出焦点
    final (f, ring, _) = painted(tester);
    const inset = TvStyle.focusInsetOnSel + TvStyle.focusRingWidth / 2;
    expect(ring!.left, closeTo(f!.left + inset, 0.01));
    expect(ring.top, closeTo(f.top + inset, 0.01));
  });

  testWidgets('拼块：底色和焦点框都按给的圆角画，焦点框在块里面（不压到旁边的块）', (tester) async {
    const radius = BorderRadius.only(
      topLeft: Radius.circular(28),
      topRight: Radius.circular(28),
      bottomLeft: Radius.circular(8),
      bottomRight: Radius.circular(8),
    );
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(radius: radius, onActivate: () {}, child: const Text('卡片内容'))),
    );
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    final (fill, ring, _) = painted(tester);
    expect(fill!.tlRadiusX, 28);
    expect(fill.blRadiusX, 8);
    // 描边的中线在块边缘里面半个线宽：整圈描边都落在块里
    const half = TvStyle.focusRingWidth / 2;
    expect(ring!.left, closeTo(fill.left + half, 0.01));
    expect(ring.width, closeTo(fill.width - 2 * half, 0.01));
    expect(ring.tlRadiusX, closeTo(28 - half, 0.01));
    expect(ring.blRadiusX, closeTo(8 - half, 0.01));
  });

  /// 块画出来的范围：底色那一层（在放大的那一层里面）换算到屏幕上的矩形
  Rect paintedRect(WidgetTester tester, Finder card) =>
      tester.getRect(find.descendant(of: card, matching: find.byType(CustomPaint)).first);

  /// 放大了多少倍（按画出来的宽和布局的宽比）
  double scaleOf(WidgetTester tester, Finder card) =>
      paintedRect(tester, card).width / tester.getSize(card).width;

  testWidgets('拿到焦点时放大：宽的块 1.03，按中心放大；失去焦点缩回', (tester) async {
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(onActivate: () {}, child: const Text('卡片内容'))),
    );
    final card = find.byType(TvCard);
    final layout = tester.getRect(card);
    expect(paintedRect(tester, card), layout);
    await tester.tap(card);
    await tester.pumpAndSettle();
    final grown = paintedRect(tester, card);
    expect(grown.width / layout.width, closeTo(1.03, 0.001));
    expect(grown.center.dx, closeTo(layout.center.dx, 0.01));
    expect(grown.center.dy, closeTo(layout.center.dy, 0.01));
    // 布局不变：放大只在画的时候，旁边的块不被挤开
    expect(tester.getRect(card), layout);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(paintedRect(tester, card), layout);
  });

  testWidgets('胶囊放大 1.1；每边多出来的不超过块之间的缝（4），宽的胶囊放大得少一点', (tester) async {
    for (final (width, expected) in [(80.0, 1.1), (160.0, 1 + 2 * Tiles.gap / 160)]) {
      await pumpCard(
        tester,
        SizedBox(width: width, child: TvCard(capsule: true, onActivate: () {}, child: const Text('胶囊'))),
      );
      final card = find.byType(TvCard);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(scaleOf(tester, card), closeTo(expected, 0.001), reason: '宽 $width');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('并排的块（节点网格）：左右多出来的不超过缝；单独的宽块左右最多多出 8，上下最多 4', (tester) async {
    // 并排：每边最多多出 4
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(growRoomX: Tiles.gap, onActivate: () {}, child: const Text('格子'))),
    );
    var card = find.byType(TvCard);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(scaleOf(tester, card), closeTo(1 + 2 * Tiles.gap / 300, 0.001));
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    // 很宽的块（订阅卡片一类）：左右最多多出 8
    await pumpCard(
      tester,
      SizedBox(width: 800, child: TvCard(onActivate: () {}, child: const Text('很宽'))),
    );
    card = find.byType(TvCard);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(scaleOf(tester, card), closeTo(1 + 2 * 8 / 800, 0.001));
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    // 很高的块：上下最多多出 4（拼块上下之间的缝）
    await pumpCard(
      tester,
      SizedBox(width: 100, height: 400, child: TvCard(onActivate: () {}, child: const Text('很高'))),
    );
    card = find.byType(TvCard);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(scaleOf(tester, card), closeTo(1 + 2 * Tiles.gap / 400, 0.001));
  });

  testWidgets('放大是一下过渡（不循环）；系统关了动画时直接到位', (tester) async {
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(onActivate: () {}, child: const Text('卡片内容'))),
    );
    final card = find.byType(TvCard);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final mid = scaleOf(tester, card);
    expect(mid, greaterThan(1.0));
    expect(mid, lessThan(1.03));
    await tester.pumpAndSettle();
    expect(scaleOf(tester, card), closeTo(1.03, 0.001));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: SizedBox(width: 300, child: TvCard(onActivate: () {}, child: const Text('另一块'))),
            ),
          ),
        ),
      ),
    );
    final other = find.byType(TvCard);
    await tester.tap(other);
    await tester.pump();
    expect(scaleOf(tester, other), closeTo(1.03, 0.001));
  });

  testWidgets('按不了的 TvChip：字和图标变淡、拿不到焦点；变淡改颜色，不套一层透明度', (tester) async {
    await pumpCard(tester, const TvChip(label: '测速', icon: Icon(Icons.speed)));

    expect(find.byType(Opacity), findsNothing);
    final text = tester.widget<RichText>(find.descendant(of: find.byType(TvChip), matching: find.byType(RichText)).last);
    expect(text.text.style!.color!.a, lessThan(0.5));
    final icon = tester.widget<RichText>(find.descendant(of: find.byType(Icon), matching: find.byType(RichText)));
    expect(icon.text.style!.color!.a, lessThan(0.5));
    expect(Focus.of(tester.element(find.text('测速'))).canRequestFocus, isFalse);
  });

  testWidgets('OK 键（Enter/Select）触发 onActivate', (tester) async {
    var activations = 0;
    await pumpCard(
      tester,
      TvCard(onActivate: () => activations++, child: const Text('卡片内容')),
    );

    // tap 聚焦并触发一次点击激活（接口约定：点击触发 onActivate）
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(activations, 1, reason: '点击应触发 onActivate');

    // 重置计数后仅按 OK（select）键，单独验证遥控器 OK 路径
    activations = 0;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(activations, 1, reason: 'OK（select）键应触发 onActivate');
  });

  testWidgets('一组拼块：块和块之间留一样的缝，只有贴着整组外轮廓的角是大圆角', (tester) async {
    final got = <String, BorderRadius>{};
    Widget tile(String name, BorderRadius r) {
      got[name] = r;
      return TvListItem(key: ValueKey(name), title: Text(name), radius: r, onActivate: () {});
    }

    await pumpCard(
      tester,
      SizedBox(
        width: 300,
        child: TvTileColumn(tiles: [
          (r) => tile('a', r),
          (r) => tile('b', r),
          (r) => tile('c', r),
        ]),
      ),
    );

    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);
    expect(got['a'], const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(got['b'], const BorderRadius.all(small));
    expect(got['c'], const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
    final a = tester.getRect(find.byKey(const ValueKey('a')));
    final b = tester.getRect(find.byKey(const ValueKey('b')));
    final c = tester.getRect(find.byKey(const ValueKey('c')));
    expect(b.top - a.bottom, Tiles.gap);
    expect(c.top - b.bottom, Tiles.gap);
  });

  testWidgets('拼块里的一行（有圆角、单行字）按块放大，不按胶囊：和两行的行放大得一样', (tester) async {
    const radius = BorderRadius.all(Radius.circular(8));
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(capsule: true, radius: radius, onActivate: () {}, child: const Text('一行'))),
    );
    final card = find.byType(TvCard);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(scaleOf(tester, card), closeTo(1.03, 0.001));
  });

  testWidgets('放大以后点哪里就是哪里：块里面的按钮按画出来的位置接点击', (tester) async {
    var inner = 0;
    await pumpCard(
      tester,
      SizedBox(
        width: 600,
        child: TvCard(
          onActivate: () {},
          child: Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              key: const ValueKey('inner'),
              behavior: HitTestBehavior.opaque,
              onTap: () => inner++,
              child: const SizedBox(width: 40, height: 40),
            ),
          ),
        ),
      ),
    );
    final card = find.byType(TvCard);
    final before = tester.getRect(find.byKey(const ValueKey('inner')));
    await tester.tap(card);
    await tester.pumpAndSettle();
    final after = tester.getRect(find.byKey(const ValueKey('inner')));
    // 放大以后按钮画到了右边一点：点它画出来的右边那一条（原来的位置以外）
    expect(after.right, greaterThan(before.right + 2));
    await tester.tapAt(Offset((before.right + after.right) / 2, after.center.dy));
    expect(inner, 1);
  });

}
