import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 不改静止画面的几处问题的回归测试。
void main() {
  group('提示条', () {
    Future<void> pumpApp(WidgetTester tester, {required bool reader}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(accessibleNavigation: reader),
        child: MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );

    testWidgets('开着读屏、提示里有按钮：不自己消失（听完一句话再找按钮，四秒来不及）', (tester) async {
      var pressed = 0;
      await pumpApp(tester, reader: true);
      SnackBarUtil.show('需要通知权限', action: SnackBarAction(label: '去设置', onPressed: () => pressed++));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('需要通知权限'), findsOneWidget);
      // 按了按钮才收起
      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      expect(pressed, 1);
      expect(find.text('需要通知权限'), findsNothing);
    });

    testWidgets('没开读屏：带按钮的照常四秒后消失；开着读屏但没有按钮的也照常消失', (tester) async {
      await pumpApp(tester, reader: false);
      SnackBarUtil.show('需要通知权限', action: SnackBarAction(label: '去设置', onPressed: () {}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('需要通知权限'), findsNothing);

      await pumpApp(tester, reader: true);
      SnackBarUtil.show('已保存');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('已保存'), findsNothing);
    });
  });

  testWidgets('CsSwitch 的颜色直接跟色调：明暗渐变的每一帧都等于当时的色调，不落在后面', (tester) async {
    Widget app(Brightness brightness) => MaterialApp(
      home: AnimatedTheme(
        data: appTheme(brightness, connected: false),
        duration: Motion.tone,
        child: const Scaffold(body: Center(child: CsSwitch(value: true))),
      ),
    );
    Color track() {
      final box = tester.widget<Container>(
        find.descendant(of: find.byType(CsSwitch), matching: find.byType(Container)).first,
      );
      return (box.decoration! as ShapeDecoration).color!;
    }

    Color thumb() => ((tester.widget<Container>(find.byKey(const ValueKey('cs-switch-thumb'))).decoration!
            as BoxDecoration)
        .color!);

    await tester.pumpWidget(app(Brightness.light));
    await tester.pumpWidget(app(Brightness.dark));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final tone = AppTone.of(tester.element(find.byType(CsSwitch)));
      expect(track(), tone.sel, reason: '第 ${i + 1} 帧轨道');
      expect(thumb(), tone.onSel, reason: '第 ${i + 1} 帧圆钮');
    }
    await tester.pumpAndSettle();
  });

  testWidgets('鼠标操作的平台、开关关着：深色和浅色下圆钮都是亮的（和侧栏连接开关的滑块一样）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(MaterialApp(
          theme: appTheme(brightness, connected: false),
          home: const Scaffold(body: Center(child: CsSwitch(value: false))),
        ));
        await tester.pumpAndSettle();
        final thumb = (tester.widget<Container>(find.byKey(const ValueKey('cs-switch-thumb'))).decoration!
                as BoxDecoration)
            .color!;
        expect(thumb, const Color(0xFFFFFFFF), reason: '$brightness');
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('CsSwitch 开关时圆钮仍然滑过去、大小渐变', (tester) async {
    Widget app(bool on) => MaterialApp(
      theme: lightTheme,
      home: Scaffold(body: Center(child: CsSwitch(value: on))),
    );
    await tester.pumpWidget(app(false));
    final from = tester.getCenter(find.byKey(const ValueKey('cs-switch-thumb'))).dx;
    expect(tester.getSize(find.byKey(const ValueKey('cs-switch-thumb'))).width, 14);
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.getCenter(find.byKey(const ValueKey('cs-switch-thumb'))).dx;
    final width = tester.getSize(find.byKey(const ValueKey('cs-switch-thumb'))).width;
    expect(mid, greaterThan(from));
    expect(width, greaterThan(14));
    expect(width, lessThan(20));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('cs-switch-thumb'))).width, 20);
    expect(tester.getCenter(find.byKey(const ValueKey('cs-switch-thumb'))).dx, greaterThan(mid));
  });

  group('FitLabel（几选一的格子里居中的一行字）', () {
    Future<void> pumpLabel(WidgetTester tester, String text, {double width = 100, double scale = 1}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              height: 46,
              child: FitLabel(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );

    testWidgets('放不下时整行缩小到正好放下，不裁字', (tester) async {
      // 测试字体每个字符宽 13：13 个字符是 169，格子只有 100
      await pumpLabel(tester, 'Follow global');
      final paragraph = tester.renderObject<RenderParagraph>(find.text('Follow global'));
      expect(paragraph.didExceedMaxLines, isFalse);
      final rect = tester.getRect(find.text('Follow global'));
      expect(rect.width, lessThanOrEqualTo(100.01));
      expect(rect.width, greaterThan(95));
    });

    testWidgets('放得下时大小不变（静止画面和原来一样）', (tester) async {
      await pumpLabel(tester, 'On');
      final rect = tester.getRect(find.text('On'));
      expect(rect.width, 26);
      expect(rect.height, 13);
      expect(rect.center.dx, closeTo(tester.getRect(find.byType(FitLabel)).center.dx, 0.01));
    });
  });

  testWidgets('SlideGrid 滑动时不带着旁边的东西重画', (tester) async {
    var paints = 0;
    Widget app(int selected) => MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: Column(
          children: [
            SlideGrid(
              count: 3,
              columns: 3,
              itemHeight: 48,
              selected: selected,
              onSelect: (_) {},
              itemBuilder: (context, i, selected) => Center(child: Text('$i')),
            ),
            CustomPaint(size: const Size(100, 100), painter: _Counter(() => paints++)),
          ],
        ),
      ),
    );
    await tester.pumpWidget(app(0));
    await tester.pumpWidget(app(2));
    await tester.pump();
    paints = 0;
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(paints, lessThanOrEqualTo(1));
    await tester.pumpAndSettle();
  });

  group('scaledExtent（固定高度的容器跟着系统字号长高）', () {
    Future<double> at(WidgetTester tester, double scale, double base) async {
      late double result;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Builder(
            builder: (context) {
              result = scaledExtent(context, base);
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('默认字号：高度不变', (tester) async {
      expect(await at(tester, 1, 26), 26);
      expect(await at(tester, 0.85, 48), 48);
    });

    testWidgets('字号放大：按比例长高，封顶 1.6 倍', (tester) async {
      expect(await at(tester, 1.3, 48), closeTo(62.4, 0.01));
      expect(await at(tester, 2, 26), closeTo(41.6, 0.01));
      expect(await at(tester, 2, 52), closeTo(83.2, 0.01));
    });
  });

  testWidgets('到期说明：1.3 倍字号就可以折成两行（英文「Expires 2027-03-01」在 1.3 倍下一行放不下）', (tester) async {
    Future<int?> maxLinesAt(double scale) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            theme: lightTheme,
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: SubscriptionReadout(
                summary: summarizeSubscription(
                  usedBytes: 1 << 30,
                  totalBytes: 100 * (1 << 30),
                  expireAt: DateTime(2027, 3, 1),
                  now: DateTime(2026, 11, 18),
                ),
              ),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.textContaining('2027-03-01')).maxLines;
    }

    expect(await maxLinesAt(1), 1);
    expect(await maxLinesAt(1.3), 2);
    expect(await maxLinesAt(2), 2);
  });
}

class _Counter extends CustomPainter {
  _Counter(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Counter old) => false;
}
