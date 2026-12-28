import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框获得焦点：整块一圈 2 宽的深蓝框，圆角和这一块自己的一致。
/// 不是底边一条线（线的两头会沿着圆角翘起来）。
void main() {
  const radius = BorderRadius.vertical(top: Radius.circular(28), bottom: Radius.circular(8));
  Widget field({bool framed = true, bool error = false, bool still = false, FocusNode? focus}) {
    final input = TextField(
      focusNode: focus,
      decoration: const InputDecoration(
        filled: true,
        labelText: '标签',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        border: InputBorder.none,
      ),
    );
    return MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: framed ? FieldFrame(radius: radius, error: error, child: input) : input,
            ),
          ),
        ),
      ),
    );
  }

  final frame = find.byKey(const ValueKey('field-frame'));
  final errorFrame = find.byKey(const ValueKey('field-frame-error'));
  double opacity(WidgetTester tester, {Finder? of}) =>
      tester.widget<AnimatedOpacity>(find.ancestor(of: of ?? frame, matching: find.byType(AnimatedOpacity)).first).opacity;
  BoxDecoration decoration(WidgetTester tester, {Finder? of}) =>
      tester.widget<DecoratedBox>(of ?? frame).decoration as BoxDecoration;
  // 动画走到一半时实际画出来的透明度
  double painted(WidgetTester tester, Finder of) =>
      tester.widget<FadeTransition>(find.ancestor(of: of, matching: find.byType(FadeTransition)).first).opacity.value;

  testWidgets('没聚焦、没出错：没有任何线；输入框的大小和标签的位置跟不包这一层时一样', (tester) async {
    await tester.pumpWidget(field(framed: false));
    final size = tester.getSize(find.byType(TextField));
    final label = tester.getTopLeft(find.text('标签'));

    await tester.pumpWidget(field());
    expect(opacity(tester), 0);
    expect(opacity(tester, of: errorFrame), 0);
    expect(tester.getSize(find.byType(TextField)), size);
    expect(tester.getTopLeft(find.text('标签')), label);
    expect(tester.getSize(find.byType(FieldFrame)), size);
  });

  testWidgets('鼠标操作的平台：没聚焦时也有一圈 1 宽的灰线，看得出哪里能填；聚焦、出错时换成 2 宽的框；大小不变', (tester) async {
    await tester.pumpWidget(field(framed: false));
    final size = tester.getSize(find.byType(TextField));
    await tester.pumpWidget(field());
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('field-line'));
    final side = (decoration(tester, of: line).border! as Border).top;
    expect(side.width, 1);
    expect(side.color, DesktopLook.fieldLine(AppTone.of(tester.element(line))));
    expect(decoration(tester, of: line).borderRadius, radius);
    expect(opacity(tester, of: line), 1);
    expect(tester.getSize(find.byType(FieldFrame)), size);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(opacity(tester), 1);
    expect(opacity(tester, of: line), 0, reason: '不留在圆角边上露出来');
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('聚焦：整块一圈 2 宽的深蓝框，圆角是给它的那个；120ms 出现；框不占位、不挡点击', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(field(focus: focus));
    final size = tester.getSize(find.byType(TextField));
    focus.requestFocus();
    await tester.pump();
    expect(opacity(tester), 1);
    expect(
      tester.widget<AnimatedOpacity>(find.ancestor(of: frame, matching: find.byType(AnimatedOpacity)).first).duration,
      Motion.press,
    );
    await tester.pumpAndSettle();

    final tone = AppTone.resolve(Brightness.light, connected: false);
    final box = decoration(tester);
    expect(box.color, isNull);
    expect(box.borderRadius, radius);
    final border = box.border! as Border;
    for (final side in [border.top, border.bottom, border.left, border.right]) {
      expect(side.width, 2);
      expect(side.color, tone.sel);
    }
    expect(tester.getSize(frame), size);
    expect(tester.getSize(find.byType(TextField)), size);
    // 点框所在的位置仍然落在输入框上
    await tester.tapAt(tester.getTopLeft(find.byType(TextField)) + const Offset(1, 1));
    expect(focus.hasFocus, isTrue);

    focus.unfocus();
    await tester.pumpAndSettle();
    expect(opacity(tester), 0);
  });

  testWidgets('出错：没聚焦也有框，是红的', (tester) async {
    await tester.pumpWidget(field(error: true));
    expect(opacity(tester, of: errorFrame), 1);
    expect(opacity(tester), 0);
    final tone = AppTone.resolve(Brightness.light, connected: false);
    expect((decoration(tester, of: errorFrame).border! as Border).top.color, tone.bad);
    expect((decoration(tester, of: errorFrame).border! as Border).top.width, 2);
  });

  testWidgets('聚焦时出错、改对：深蓝框和红框互相淡入淡出，不直接换色', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(field(focus: focus));
    focus.requestFocus();
    await tester.pumpAndSettle();
    for (final error in [true, false]) {
      await tester.pumpWidget(field(focus: focus, error: error));
      await tester.pump(Motion.press ~/ 2);
      expect(painted(tester, frame), inExclusiveRange(0, 1), reason: '出错：$error');
      expect(painted(tester, errorFrame), inExclusiveRange(0, 1), reason: '出错：$error');
      await tester.pumpAndSettle();
      expect(painted(tester, errorFrame), error ? 1 : 0);
      expect(painted(tester, frame), error ? 0 : 1);
    }
  });

  testWidgets('系统关了动画：直接出现', (tester) async {
    await tester.pumpWidget(field(still: true));
    expect(
      tester.widget<AnimatedOpacity>(find.ancestor(of: frame, matching: find.byType(AnimatedOpacity)).first).duration,
      Duration.zero,
    );
  });
}
