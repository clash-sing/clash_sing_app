import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 电视对话框里放不下的文字：↑↓ 一次滚几行由看得见的高度决定，一路按过去不跳过任何一行。
void main() {
  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const rows = 12;

  /// 2 倍字号时一行的高度
  const line = TvStyle.body * 1.5 * 2;

  Finder row(int i) => find.text('第 $i 行');
  ScrollPosition position(WidgetTester tester) => Scrollable.of(tester.element(row(0))).position;

  /// 文字区高 [height]，下面一颗按钮；焦点先在按钮上，按 ↑ 进到文字里
  /// [scaler] 不传就是线性的 2 倍
  Future<FocusNode> pumpText(WidgetTester tester, double height, {TextScaler? scaler}) async {
    tester.view.physicalSize = const Size(853, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final button = FocusNode();
    addTearDown(button.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: tvLightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: scaler),
        child: child!,
      ),
      home: Scaffold(
        body: Column(
          children: [
            SizedBox(
              width: 400,
              height: height,
              child: TvScrollText(
                child: Column(
                  children: [
                    for (var i = 0; i < rows; i++)
                      Text('第 $i 行', style: const TextStyle(fontSize: TvStyle.body, height: 1.5)),
                  ],
                ),
              ),
            ),
            TextButton(focusNode: button, autofocus: true, onPressed: () {}, child: const Text('示例按钮')),
          ],
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.getSize(row(0)).height, scaler == null ? line : scaler.scale(TvStyle.body) * 1.5);
    expect(position(tester).maxScrollExtent, greaterThan(0), reason: '文字放得下，测不出滚动');
    expect(button.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(up);
    await tester.pump();
    expect(button.hasPrimaryFocus, isFalse, reason: '按 ↑ 应该进到文字里');
    return button;
  }

  /// 现在整行（上沿和下沿）都在滚动区域里的行
  Set<int> shownRows(WidgetTester tester) {
    final viewport = tester.getRect(find.ancestor(of: row(0), matching: find.byType(Scrollable)).first);
    return {
      for (var i = 0; i < rows; i++)
        if (tester.getRect(row(i)).top >= viewport.top - 0.01 && tester.getRect(row(i)).bottom <= viewport.bottom + 0.01) i,
    };
  }

  /// 一路按 [key]，到滚不动为止；返回路上没有整行露出来过的行
  Future<List<int>> missedOnTheWay(WidgetTester tester, LogicalKeyboardKey key) async {
    final end = key == down ? position(tester).maxScrollExtent : position(tester).minScrollExtent;
    final seen = shownRows(tester);
    for (var i = 0; i < rows * 2 && position(tester).pixels != end; i++) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      seen.addAll(shownRows(tester));
    }
    expect(position(tester).pixels, end, reason: '一路按到头应该滚到头');
    return [for (var i = 0; i < rows; i++) if (!seen.contains(i)) i];
  }

  // 文字区上边有 8 的内边距：放得下几行按去掉它以后的高度算
  for (final (height, fits) in [
    (56.0, 1),
    (69.0, 1),
    (99.0, 1),
    (104.0, 2),
    (130.0, 2),
    // 三行本身放得下，加上内边距就放不下
    (144.0, 2),
    (152.0, 3),
    (159.0, 3),
    (210.0, 4),
  ]) {
    testWidgets('看得见的高度 $height（放得下 $fits 行）：一路按 ↓ 到底、一路按 ↑ 到顶，每一行都整行露出来过', (tester) async {
      final button = await pumpText(tester, height);
      expect(await missedOnTheWay(tester, down), isEmpty, reason: '往下走时有的行没有整行露出来');
      expect(await missedOnTheWay(tester, up), isEmpty, reason: '往上走时有的行没有整行露出来');

      // 到头以后 ↓ 交给方向遍历：回到按钮
      await missedOnTheWay(tester, down);
      await tester.sendKeyEvent(down);
      await tester.pump();
      expect(button.hasPrimaryFocus, isTrue);
    });
  }

  testWidgets('系统字号不按比例放大（大字放大得少）：按真画出来的行高滚，每一行都整行露出来过', (tester) async {
    for (final height in [69.0, 99.0, 110.0, 159.0]) {
      await pumpText(tester, height, scaler: const _NonLinearScaler());
      expect(await missedOnTheWay(tester, down), isEmpty, reason: '高 $height：往下走时有的行没有整行露出来');
      expect(await missedOnTheWay(tester, up), isEmpty, reason: '高 $height：往上走时有的行没有整行露出来');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('看得见的高度放得下三行：按一下滚三行，长按的连发也是', (tester) async {
    for (final height in [152.0, 159.0, 210.0]) {
      await pumpText(tester, height);
      await tester.sendKeyDownEvent(down);
      await tester.pump();
      expect(position(tester).pixels, line * 3, reason: '高 $height');
      await tester.sendKeyRepeatEvent(down);
      await tester.pump();
      expect(position(tester).pixels, line * 6, reason: '高 $height');
      await tester.sendKeyUpEvent(down);
      await tester.sendKeyEvent(up);
      await tester.pump();
      expect(position(tester).pixels, line * 3, reason: '高 $height');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('看得见的高度连一行都不到：仍然滚得动，一次一行', (tester) async {
    for (final height in [20.0, 40.0]) {
      await pumpText(tester, height);
      await tester.sendKeyEvent(down);
      await tester.pump();
      expect(position(tester).pixels, line, reason: '高 $height');
      await missedOnTheWay(tester, down);
      await missedOnTheWay(tester, up);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// 不按比例的系统字号（Android 14 起）：8 号以下放大到 2 倍，再往上放大得越来越少，16 号字放大到 28
class _NonLinearScaler extends TextScaler {
  const _NonLinearScaler();

  @override
  double scale(double fontSize) => fontSize <= 8 ? fontSize * 2 : 16 + (fontSize - 8) * 1.5;

  @override
  double get textScaleFactor => 2;
}
