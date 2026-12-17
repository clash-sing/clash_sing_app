import 'dart:ui' show Tristate;

import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_option_row.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 行内选值：一行左边写这是什么，右边一排能拿焦点的选项，现在用的那个是深蓝底。
/// 左右键在选项之间走，确认键选中；不用再弹一层对话框。
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  Finder chip(String rowKey, String label) =>
      find.ancestor(of: find.descendant(of: find.byKey(ValueKey(rowKey)), matching: find.text(label)), matching: find.byType(TvCard));
  bool focused(WidgetTester tester, String rowKey, String label) => Focus.of(tester.element(find.descendant(
        of: chip(rowKey, label),
        matching: find.text(label),
      ))).hasFocus;

  testWidgets('现在用的那个是深蓝底；出现时焦点落在它上面', (tester) async {
    await pump(
      tester,
      TvOptionRow<int>(
        key: const ValueKey('row'),
        title: '主题',
        options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
        value: 1,
        onPick: (_) {},
        autofocus: true,
      ),
    );
    expect(tester.widget<TvCard>(chip('row', '浅色')).selected, isTrue);
    expect(tester.widget<TvCard>(chip('row', '系统')).selected, isFalse);
    expect(focused(tester, 'row', '浅色'), isTrue);
  });

  testWidgets('左右键在选项之间走（只挪焦点，不改值）；确认键才选中', (tester) async {
    final picked = <int>[];
    await pump(
      tester,
      TvOptionRow<int>(
        key: const ValueKey('row'),
        title: '主题',
        options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
        value: 0,
        onPick: picked.add,
        autofocus: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused(tester, 'row', '浅色'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused(tester, 'row', '深色'), isTrue);
    expect(picked, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(picked, [2]);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('从上一行按下键进来：落在这一行现在用的那个上，不按几何落到最近的那个', (tester) async {
    await pump(
      tester,
      Column(children: [
        TvOptionRow<int>(
          key: const ValueKey('a'),
          title: '排序',
          options: const [('默认', 0), ('名称', 1), ('延迟', 2)],
          value: 0,
          onPick: (_) {},
          autofocus: true,
        ),
        TvOptionRow<int>(
          key: const ValueKey('b'),
          title: '等级',
          options: const [('默认', 0), ('INFO', 1), ('WARN', 2), ('ERROR', 3)],
          value: 1,
          onPick: (_) {},
        ),
      ]),
    );
    expect(focused(tester, 'a', '默认'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focused(tester, 'b', 'INFO'), isTrue);
    // 往回走也一样
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focused(tester, 'a', '默认'), isTrue);
  });

  testWidgets('每个选项都是能按的项：最矮 48，和别的胶囊按钮一样高', (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: TvOptionRow<int>(
          key: const ValueKey('row'),
          title: '主题',
          options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
          value: 0,
          onPick: (_) {},
        ),
      ),
    );
    for (final label in ['系统', '浅色', '深色']) {
      expect(tester.getSize(chip('row', label)).height, greaterThanOrEqualTo(48), reason: label);
    }
    expect(tester.getSize(chip('row', '浅色')).height, TvStyle.chipHeight);
  });

  testWidgets('一行只比选项高出上下各 6（不再按一行触控高度另外撑高）：同屏放得下更多项', (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: TvOptionRow<int>(
          key: const ValueKey('row'),
          title: '主题',
          options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
          value: 0,
          onPick: (_) {},
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('row'))).height, lessThanOrEqualTo(TvStyle.chipHeight + 12));
  });

  testWidgets('下键不跳行：下一行的选项和这里的选项上下不对齐时，也落到紧挨着的下一行', (tester) async {
    await pump(
      tester,
      Column(children: [
        // 选项多，第一个选项在左边，和下一行靠右的选项上下不重叠
        TvOptionRow<int>(
          key: const ValueKey('a'),
          title: '语言',
          options: const [('跟随系统', 0), ('English', 1), ('简体中文', 2), ('繁體中文', 3), ('日本語', 4), ('한국어', 5)],
          value: 0,
          onPick: (_) {},
          autofocus: true,
        ),
        TvOptionRow<int>(
          key: const ValueKey('b'),
          title: '排序',
          options: const [('默认', 0), ('延迟', 1)],
          value: 1,
          onPick: (_) {},
        ),
        // 再往下是整行宽的一项：和「跟随系统」上下重叠，但隔着一行
        SizedBox(
          width: double.infinity,
          child: TvCard(key: const ValueKey('c'), onActivate: () {}, child: const Text('代理日志')),
        ),
      ]),
    );
    expect(focused(tester, 'a', '跟随系统'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 'b', '延迟'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('代理日志'))).hasFocus, isTrue);
    // 往回走：上键回到上一行现在用的那个
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(tester, 'b', '延迟'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(tester, 'a', '跟随系统'), isTrue);
  });

  testWidgets('选项折成两行时：右键从第一行最后一个走到第二行第一个，左键走回来', (tester) async {
    await pump(
      tester,
      SizedBox(
        width: 420,
        child: TvOptionRow<int>(
          key: const ValueKey('row'),
          title: '日志等级',
          options: const [('默认', 0), ('OFF', 1), ('TRACE', 2), ('DEBUG', 3), ('INFO', 4), ('WARN', 5)],
          value: 0,
          onPick: (_) {},
          autofocus: true,
        ),
      ),
    );
    final labels = ['默认', 'OFF', 'TRACE', 'DEBUG', 'INFO', 'WARN'];
    double top(String l) => tester.getTopLeft(chip('row', l)).dy;
    expect(top('WARN'), greaterThan(top('默认')), reason: '前提：选项折成了两行');
    for (final l in labels.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(focused(tester, 'row', l), isTrue, reason: l);
    }
    for (final l in labels.reversed.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focused(tester, 'row', l), isTrue, reason: l);
    }
  });

  testWidgets('选项的字在块里上下居中', (tester) async {
    await pump(
      tester,
      TvOptionRow<int>(
        key: const ValueKey('row'),
        title: '主题',
        options: const [('系统', 0), ('浅色', 1)],
        value: 0,
        onPick: (_) {},
      ),
    );
    final block = tester.getRect(chip('row', '浅色'));
    final text = tester.getRect(find.text('浅色'));
    // 字的框只有一行字高（没被撑满整块后把字画在顶上），并且在块的正中
    expect(text.height, lessThan(block.height - 12 - 1));
    expect((text.center.dy - block.center.dy).abs(), lessThan(1.0));
  });

  testWidgets('焦点进到这一行时整行滚进屏幕（不只是拿焦点的那个选项）', (tester) async {
    await pump(
      tester,
      ListView(children: [
        SizedBox(
          width: double.infinity,
          child: TvCard(autofocus: true, onActivate: () {}, child: const Text('上一项')),
        ),
        // 下一行整个在屏幕外
        const SizedBox(height: 700),
        TvOptionRow<int>(
          key: const ValueKey('row'),
          title: '日志等级',
          options: const [('默认', 0), ('INFO', 1)],
          value: 0,
          onPick: (_) {},
        ),
        const SizedBox(height: 600),
      ]),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 'row', '默认'), isTrue);
    final row = tester.getRect(find.byKey(const ValueKey('row')));
    expect(tester.getRect(find.byKey(const ValueKey('row'))).top, greaterThan(0));
    expect(row.bottom, lessThanOrEqualTo(720));
    expect(row.top, greaterThanOrEqualTo(0));
  });

  testWidgets('左右键走到头就停在这一行，不跳到别的行', (tester) async {
    await pump(
      tester,
      Column(children: [
        TvOptionRow<int>(
          key: const ValueKey('a'),
          title: '主题',
          options: const [('系统', 0), ('浅色', 1)],
          value: 0,
          onPick: (_) {},
          autofocus: true,
        ),
        // 下一行的选项更多，最左边的选项比上一行的更靠左
        TvOptionRow<int>(
          key: const ValueKey('b'),
          title: '语言',
          options: const [('跟随系统', 0), ('English', 1), ('简体中文', 2), ('繁體中文', 3)],
          value: 0,
          onPick: (_) {},
        ),
      ]),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(focused(tester, 'a', '系统'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused(tester, 'a', '浅色'), isTrue);
  });

  testWidgets('点按（空鼠）别的选项：选中的和拿焦点的是同一个', (tester) async {
    var value = 0;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(children: [
          SizedBox(
            width: double.infinity,
            child: TvCard(autofocus: true, onActivate: () {}, child: const Text('上一项')),
          ),
          TvOptionRow<int>(
            key: const ValueKey('row'),
            title: '主题',
            options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
            value: value,
            onPick: (v) => setState(() => value = v),
          ),
        ]),
      ),
    );
    await tester.tap(chip('row', '深色'));
    await tester.pumpAndSettle();
    expect(tester.widget<TvCard>(chip('row', '深色')).selected, isTrue);
    expect(focused(tester, 'row', '深色'), isTrue);
  });

  testWidgets('读屏：每个选项是按钮，读出这一行的名字和选项名，带选中状态', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      TvOptionRow<int>(
        key: const ValueKey('row'),
        title: '主题',
        options: const [('系统', 0), ('浅色', 1)],
        value: 1,
        onPick: (_) {},
      ),
    );
    final data = tester.getSemantics(chip('row', '浅色')).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(data.flagsCollection.isSelected, Tristate.isTrue);
    expect(tester.getSemantics(chip('row', '系统')).getSemanticsData().flagsCollection.isSelected, Tristate.isFalse);
    expect(data.label, contains('主题'));
    expect(data.label, contains('浅色'));
    handle.dispose();
  });

  testWidgets('在现在用的那个上按确认键（等于不改）以后再挪，焦点不会被拉回去', (tester) async {
    await pump(
      tester,
      TvOptionRow<int>(
        key: const ValueKey('row'),
        title: '主题',
        options: const [('系统', 0), ('浅色', 1), ('深色', 2)],
        value: 0,
        onPick: (_) {},
        autofocus: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(focused(tester, 'row', '浅色'), isTrue);
  });
}
