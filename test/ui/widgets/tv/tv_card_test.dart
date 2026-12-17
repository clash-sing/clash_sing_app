import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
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

  /// 焦点框：块外面一圈正文色的描边
  /// 先画底色那一块，再在外面画焦点框
  PaintPattern focusRing() => paints
    ..rrect(style: PaintingStyle.fill)
    ..rrect(style: PaintingStyle.stroke, color: tone.ink, strokeWidth: TvStyle.focusRingWidth);

  testWidgets('TvCard 可获得焦点，聚焦后块外面出现正文色的焦点框', (tester) async {
    // 提供 onActivate：卡片可聚焦性与 onActivate 联动（enabled 跟随回调非空），
    // 实际使用中可聚焦卡片必有激活回调
    await pumpCard(
      tester,
      TvCard(onActivate: () {}, child: const Text('卡片内容')),
    );

    // 初始无焦点：没有焦点框
    expect(tester.renderObject(find.byType(TvCard)), isNot(focusRing()));

    // tap 使其获得焦点（TvCard 内部点击即 requestFocus）
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('卡片内容'))).hasFocus,
      isTrue,
      reason: 'tap 后 TvCard 应持有焦点',
    );
    expect(tester.renderObject(find.byType(TvCard)), focusRing());
  });

  testWidgets('选中的块是深蓝底；它拿到焦点时深蓝底和焦点框同时在', (tester) async {
    await pumpCard(
      tester,
      TvCard(selected: true, onActivate: () {}, child: const Text('卡片内容')),
    );
    final fill = paints..rrect(style: PaintingStyle.fill, color: tone.sel);
    expect(tester.renderObject(find.byType(TvCard)), fill);
    expect(tester.renderObject(find.byType(TvCard)), isNot(focusRing()));

    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(tester.renderObject(find.byType(TvCard)), fill);
    expect(tester.renderObject(find.byType(TvCard)), focusRing());
  });

  testWidgets('焦点框画在块的外面：比底色那一块大出一圈', (tester) async {
    await pumpCard(
      tester,
      SizedBox(width: 300, child: TvCard(onActivate: () {}, child: const Text('卡片内容'))),
    );
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    RRect? fillRect, ringRect;
    expect(
      tester.renderObject(find.byType(TvCard)),
      paints
        ..something((method, args) {
          if (method == #drawRRect) {
            final paint = args[1] as Paint;
            if (paint.style == PaintingStyle.fill) fillRect ??= args[0] as RRect;
            if (paint.style == PaintingStyle.stroke) ringRect = args[0] as RRect;
          }
          return ringRect != null;
        }),
    );
    expect(fillRect, isNotNull);
    // 描边的中线离块边缘 = 隔开的距离 + 半个线宽
    const out = TvStyle.focusRingGap + TvStyle.focusRingWidth / 2;
    expect(ringRect!.left, closeTo(fillRect!.left - out, 0.01));
    expect(ringRect!.width, closeTo(fillRect!.width + 2 * out, 0.01));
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
}
