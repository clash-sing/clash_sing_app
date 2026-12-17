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

  testWidgets('拿到焦点时不放大：拼块之间的缝不被挤掉，靠边的块不被推出屏幕', (tester) async {
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(onActivate: () {}, child: const Text('卡片内容'))),
    );
    final before = tester.getRect(find.text('卡片内容'));
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('卡片内容')), before);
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
}
