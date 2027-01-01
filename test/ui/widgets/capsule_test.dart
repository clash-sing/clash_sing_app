import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 胶囊只有三档：读数（高 26、11 号 w600）、动作（高 32、13 号 w700）、
/// 标题栏（高 38、13 号 w700）。可点的范围一律不小于 48。
void main() {
  const body = ValueKey('body');

  Future<void> pump(WidgetTester tester, Widget child, {double textScale = 1}) => tester.pumpWidget(
    MaterialApp(
      theme: lightTheme,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  for (final (size, height, fontSize, weight) in [
    (CapsuleSize.readout, 26.0, 11.0, FontWeight.w600),
    (CapsuleSize.action, 32.0, 13.0, FontWeight.w700),
    (CapsuleSize.header, 38.0, 13.0, FontWeight.w700),
  ]) {
    testWidgets('${size.name}：看得见的高 $height，字 $fontSize 号，可点的范围不小于 48', (tester) async {
      var taps = 0;
      await pump(
        tester,
        Capsule(
          size: size,
          bodyKey: body,
          color: const Color(0xFFEEEEEE),
          onTap: () => taps++,
          child: CapsuleLabel('重试', size: size, color: const Color(0xFF000000)),
        ),
      );
      expect(tester.getSize(find.byKey(body)).height, height);
      final style = tester.widget<Text>(find.text('重试')).style!;
      expect(style.fontSize, fontSize);
      expect(style.fontWeight, weight);
      final touch = tester.getSize(find.byType(Capsule));
      expect(touch.height, greaterThanOrEqualTo(48));
      expect(touch.width, greaterThanOrEqualTo(48));
      // 胶囊外面、48 以内的地方也能点
      await tester.tapAt(tester.getTopLeft(find.byType(Capsule)) + const Offset(2, 2));
      expect(taps, 1);
    });
  }

  testWidgets('系统字号调大：胶囊跟着长高（封顶 1.6 倍），不裁字', (tester) async {
    await pump(
      tester,
      Capsule(
        size: CapsuleSize.action,
        bodyKey: body,
        color: const Color(0xFFEEEEEE),
        onTap: () {},
        child: const CapsuleLabel('重试', size: CapsuleSize.action, color: Color(0xFF000000)),
      ),
      textScale: 2,
    );
    expect(tester.getSize(find.byKey(body)).height, (32 * 1.6).roundToDouble());
    expect(tester.takeException(), isNull);
  });

  testWidgets('grow: false：高度写死（订阅失败那一行靠它不被撑高）', (tester) async {
    await pump(
      tester,
      Capsule(
        size: CapsuleSize.action,
        grow: false,
        bodyKey: body,
        color: const Color(0xFFEEEEEE),
        onTap: () {},
        child: const CapsuleLabel('重试', size: CapsuleSize.action, color: Color(0xFF000000), maxScale: 1.3),
      ),
      textScale: 2,
    );
    expect(tester.getSize(find.byKey(body)).height, 32);
  });

  testWidgets('不能点（onTap 为空）：读屏报停用', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      const Capsule(
        size: CapsuleSize.action,
        color: Color(0xFFEEEEEE),
        onTap: null,
        child: CapsuleLabel('清空', size: CapsuleSize.action, color: Color(0xFF000000)),
      ),
    );
    expect(
      tester.getSemantics(find.byType(Capsule)),
      matchesSemantics(label: '清空', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    handle.dispose();
  });

  // 实心的胶囊（深蓝、报警红）：底和对话框、页面的底色差得很远，只画一圈里面的反色框，
  // 浅色主题下白框和白底连成一片。外面再加一圈深蓝，画在形状外侧，不占位置
  for (final brightness in Brightness.values) {
    testWidgets('鼠标操作的平台、${brightness.name}：实心胶囊拿到键盘焦点时，里面一圈反色、外面一圈深蓝，大小不变', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final tone = AppTone.resolve(brightness, connected: false);
        for (final (fill, inner) in [(tone.sel, tone.onSel), (tone.bad, tone.page)]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness, connected: false),
              home: Scaffold(
                body: Center(
                  child: Capsule(
                    size: CapsuleSize.action,
                    color: fill,
                    onTap: () {},
                    child: CapsuleLabel('连接', size: CapsuleSize.action, color: inner),
                  ),
                ),
              ),
            ),
          );
          final before = tester.getSize(find.byType(Pressable));
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(tester.getSize(find.byType(Pressable)), before, reason: '焦点框改变了布局尺寸');
          final borders = tester
              .widgetList<DecoratedBox>(find.descendant(of: find.byType(Pressable), matching: find.byType(DecoratedBox)))
              .map((b) => b.decoration)
              .whereType<BoxDecoration>()
              .map((d) => d.border)
              .whereType<Border>()
              .toList();
          expect(
            borders.where((b) => b.top.color == inner && b.top.width == 2 && b.top.strokeAlign == BorderSide.strokeAlignInside),
            hasLength(1),
            reason: '里面那一圈反色的框不在：$borders',
          );
          expect(
            borders.where((b) => b.top.color == tone.sel && b.top.width == 2 && b.top.strokeAlign == BorderSide.strokeAlignOutside),
            hasLength(1),
            reason: '外面那一圈深蓝的框不在：$borders',
          );
          // 换下一种底色前把焦点放掉，下一轮从头 Tab 进来
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpWidget(const SizedBox());
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('鼠标操作的平台：面板色的胶囊拿到焦点时只有一圈深蓝的框，不加外圈', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final tone = AppTone.resolve(Brightness.light, connected: false);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          home: Scaffold(
            body: Center(
              child: Capsule(
                size: CapsuleSize.action,
                color: tone.card,
                onTap: () {},
                child: CapsuleLabel('取消', size: CapsuleSize.action, color: tone.ink),
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final outside = tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byType(Pressable), matching: find.byType(DecoratedBox)))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.border)
          .whereType<Border>()
          .where((b) => b.top.strokeAlign == BorderSide.strokeAlignOutside);
      expect(outside, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
