import 'package:clash_sing_app/src/theme/app_theme.dart';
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
    expect(tester.getSize(find.byKey(body)).height, closeTo(32 * 1.6, 0.01));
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
}
