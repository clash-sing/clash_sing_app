import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 可达性与性能几处问题的回归测试。
void main() {
  Widget app(Widget child, {bool still = false}) => MaterialApp(
    theme: lightTheme,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  group('触控目标不小于 48', () {
    testWidgets('圆形图标按钮：看得见的圆是 38，可点的范围是 48', (tester) async {
      await tester.pumpWidget(app(RoundIconButton(icon: CsIcons.add, tooltip: '添加', onTap: () {})));
      final size = tester.getSize(find.bySemanticsLabel('添加'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('Pressable 的 minTouch：内容再小，可点的范围也有 48', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        app(Pressable(minTouch: 48, onTap: () => taps++, child: const SizedBox(key: ValueKey('pill'), width: 30, height: 20))),
      );
      final pill = tester.getRect(find.byKey(const ValueKey('pill')));
      // 内容本身不变大
      expect(pill.size, const Size(30, 20));
      // 点在内容上方 12 的地方（内容之外、48 之内）也算点中
      await tester.tapAt(pill.topCenter - const Offset(0, 12));
      expect(taps, 1);
    });

    testWidgets('SlideStrip：每一项可点的高度有 48，选中的胶囊仍然只包住内容', (tester) async {
      var tapped = -1;
      await tester.pumpWidget(
        app(
          SlideStrip(
            count: 3,
            selected: 0,
            onSelect: (i) => tapped = i,
            itemBuilder: (context, i, sel) => SizedBox(key: ValueKey('item-$i'), width: 60, height: 30),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final item = tester.getRect(find.byKey(const ValueKey('item-1')));
      await tester.tapAt(item.bottomCenter + const Offset(0, 7));
      expect(tapped, 1);
      expect(tester.getSize(find.byKey(const ValueKey('slide-capsule'))).height, 30);
    });
  });

  testWidgets('SlideStrip：按住一项再松手，胶囊对准的位置不带按压缩放的偏移', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      app(
        StatefulBuilder(
          builder: (context, setState) => SlideStrip(
            count: 3,
            selected: selected,
            onSelect: (i) => setState(() => selected = i),
            itemBuilder: (context, i, sel) => SizedBox(key: ValueKey('item-$i'), width: 60, height: 30),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 按住（缩小动画走完）再松手
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('item-2'))));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    final capsule = tester.getRect(find.byKey(const ValueKey('slide-capsule')));
    final item = tester.getRect(find.byKey(const ValueKey('item-2')));
    expect(capsule.left, closeTo(item.left, 0.01));
    expect(capsule.width, closeTo(item.width, 0.01));
    expect(capsule.height, 30);
  });

  testWidgets('摊开排的 SlideStrip（底部导航）：点在两项中间的空隙里，算点中离得近的那一项', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      app(
        SizedBox(
          width: 320,
          child: SlideStrip(
            count: 3,
            selected: 0,
            spaceBetween: true,
            onSelect: taps.add,
            itemBuilder: (context, i, sel) => SizedBox(key: ValueKey('item-$i'), width: 60, height: 30),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final one = tester.getRect(find.byKey(const ValueKey('item-1')));
    final two = tester.getRect(find.byKey(const ValueKey('item-2')));
    final gap = two.left - one.right;
    expect(gap, greaterThan(40));

    // 空隙里靠左：第 1 项
    await tester.tapAt(Offset(one.right + gap * 0.25, one.center.dy));
    // 空隙里靠右：第 2 项
    await tester.tapAt(Offset(one.right + gap * 0.75, one.center.dy));
    // 点在项上：照常，只回调一次
    await tester.tapAt(two.center);
    expect(taps, [1, 2, 2]);
  });

  group('读屏', () {
    testWidgets('没单独给读屏名称的拼块是一个节点：名字（里面的文字）、按钮、可点都在同一个节点上', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        app(Tile(radius: BorderRadius.zero, expanded: false, onTap: () {}, child: const Text('示例订阅'))),
      );
      final node = tester.getSemantics(find.bySemanticsLabel('示例订阅'));
      // ignore: deprecated_member_use
      expect(node, containsSemantics(label: '示例订阅', isButton: true, hasTapAction: true, hasExpandedState: true));
      handle.dispose();
    });

    testWidgets('键盘焦点落在已选中的深蓝拼块上：焦点框换成看得见的颜色', (tester) async {
      await tester.pumpWidget(
        app(Pressable(selected: true, onTap: () {}, child: const SizedBox(key: ValueKey('p'), width: 80, height: 48))),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final tone = AppTone.of(tester.element(find.byKey(const ValueKey('p'))));
      final box = tester.widget<DecoratedBox>(
        find.ancestor(of: find.byKey(const ValueKey('p')), matching: find.byType(DecoratedBox)).first,
      );
      expect(((box.decoration as BoxDecoration).border! as Border).top.color, tone.onSel);
    });

    testWidgets('圆形图标按钮在读屏里只有一个节点：名称在按钮上，不另外再挂一个同名的提示节点', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(RoundIconButton(icon: CsIcons.add, tooltip: '添加', onTap: () {})));
      final node = tester.getSemantics(find.bySemanticsLabel('添加'));
      expect(node.tooltip, isEmpty);
      // 提示文字没有单独的语义节点
      expect(tester.widget<Tooltip>(find.byType(Tooltip)).excludeFromSemantics, isTrue);
      handle.dispose();
    });

    testWidgets('CsSwitch 报开关状态', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(const CsSwitch(value: true)));
      final node = tester.getSemantics(find.byType(CsSwitch));
      // ignore: deprecated_member_use
      expect(node, containsSemantics(hasToggledState: true, isToggled: true));
      handle.dispose();
    });

    testWidgets('关闭态的开关看得见：轨道有灰色描边，不是只靠一层很淡的底色', (tester) async {
      await tester.pumpWidget(app(const CsSwitch(value: false)));
      await tester.pumpAndSettle();
      final tone = AppTone.of(tester.element(find.byType(CsSwitch)));
      // 轨道现在是普通的 Container（颜色直接取色调，不走隐式动画）
      final track = tester.widget<Container>(
        find.descendant(of: find.byType(CsSwitch), matching: find.byType(Container)).first,
      );
      final shape = (track.decoration! as ShapeDecoration).shape as StadiumBorder;
      expect(shape.side.color, tone.mut);
      expect(shape.side.width, greaterThanOrEqualTo(1.5));
    });

    testWidgets('开关的圆钮是画出来的实际大小：开 20，关 14，不被描边挤小', (tester) async {
      await tester.pumpWidget(app(const CsSwitch(value: true)));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const ValueKey('cs-switch-thumb'))), const Size(20, 20));
      await tester.pumpWidget(app(const CsSwitch(value: false)));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const ValueKey('cs-switch-thumb'))), const Size(14, 14));
      expect(tester.getSize(find.byType(CsSwitch)), const Size(44, 26));
    });

    testWidgets('Pressable 能报「已展开 / 已收起」', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(Pressable(expanded: true, semanticLabel: '添加规则', onTap: () {}, child: const Text('x'))));
      final node = tester.getSemantics(find.bySemanticsLabel('添加规则'));
      // ignore: deprecated_member_use
      expect(node, containsSemantics(hasExpandedState: true, isExpanded: true));
      handle.dispose();
    });
  });

  group('减少动态效果', () {
    testWidgets('系统关闭动画时，SpinWhile 不转', (tester) async {
      await tester.pumpWidget(app(const SpinWhile(active: true, child: Icon(CsIcons.refresh)), still: true));
      await tester.pump(const Duration(milliseconds: 300));
      final turns = tester
          .widget<RotationTransition>(find.descendant(of: find.byType(SpinWhile), matching: find.byType(RotationTransition)))
          .turns;
      expect(turns.value, 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('没关动画时，SpinWhile 在转', (tester) async {
      await tester.pumpWidget(app(const SpinWhile(active: true, child: Icon(CsIcons.refresh))));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(app(const SizedBox()));
    });
  });
}
