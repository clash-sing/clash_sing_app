import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:drift/native.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/add_rule_inline.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 深蓝只留给「选中」，每页最多一个深蓝的动作。
Widget _app({ValueChanged<bool>? onOpenChanged, ValueChanged<AppendRuleEntry>? onAdded}) => MaterialApp(
  theme: lightTheme,
  localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
  supportedLocales: S.supportedLocales,
  locale: const Locale('zh'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AddRuleInline(profileId: null, joinBottom: false, onAdded: onAdded ?? (_) {}, onOpenChanged: onOpenChanged),
    ),
  ),
);

void main() {
  final opened = <AppDatabase>[];
  tearDown(() async {
    sl.reset();
    for (final db in opened) {
      await db.close();
    }
    opened.clear();
  });

  Future<void> pump(WidgetTester tester) async {
    // 添加规则的表单要一个规则仓库：给它一个内存库（建库要在真实事件循环里）
    await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      opened.add(db);
    });
    await tester.pumpWidget(_app());
  }

  Future<void> typeRule(WidgetTester tester, String value) async {
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('rule-value')), value);
    await tester.pump();
  }

  testWidgets('规则落库以后页面已经不在了（保存完成前切了范围或离开）：仍然通知上层，配置才会更新', (tester) async {
    final added = <AppendRuleEntry>[];
    await pump(tester);
    await tester.pumpWidget(_app(onAdded: added.add));
    await typeRule(tester, 'example.com');
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    await tester.tap(find.text(l10n.add).last);
    // 写库还没回来，这块表单就被撤掉了
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(added, hasLength(1));
  });

  testWidgets('写库期间又提交了一次（按钮和键盘的完成键）：只写一条', (tester) async {
    final added = <AppendRuleEntry>[];
    await pump(tester);
    await tester.pumpWidget(_app(onAdded: added.add));
    await typeRule(tester, 'example.com');
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    await tester.tap(find.text(l10n.add).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(added, hasLength(1));
    expect(sl<AppendRuleRepository>().globalRules(), hasLength(1));
  });

  Color circleColor(WidgetTester tester) {
    final box = tester.widget<Container>(find.byKey(const ValueKey('add-rule-mark')));
    return (box.decoration as BoxDecoration).color!;
  }

  testWidgets('收起时「+」是深蓝（这一页唯一的主要动作）；展开后它变成「×」，退成中性色，深蓝让给「添加」', (tester) async {
    await pump(tester);
    final tone = AppTone.resolve(Brightness.light, connected: false);
    expect(circleColor(tester), tone.sel);

    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(circleColor(tester), isNot(tone.sel));
    expect(circleColor(tester), tone.page);
    // 「添加」还是深蓝
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    final add = tester.widget<Text>(find.text(l10n.add).last);
    expect(add.style?.color, tone.onSel);
  });

  testWidgets('规则值输入框：聚焦时是整块一圈的框，不是底边一条线；值不合规时是红框', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('rule-value'));
    final d = tester.widget<TextField>(input).decoration!;
    for (final b in [d.border, d.enabledBorder, d.focusedBorder]) {
      expect(b!.borderSide, BorderSide.none, reason: '$b 画了线');
    }
    final frame = find.ancestor(of: input, matching: find.byType(FieldFrame));
    expect(frame, findsOneWidget);
    // 圆角和这一块自己的一样（组里中间的一块：四个角都是小圆角）
    expect(tester.widget<FieldFrame>(frame).radius, const BorderRadius.all(Radius.circular(Tiles.inner)));
    expect(tester.widget<FieldFrame>(frame).error, isFalse);

    // 空着就点「添加」：不合规
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.pump();
    expect(tester.widget<FieldFrame>(frame).error, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('「取消」「添加」是胶囊（动作），上面的去向三格是拼块（选中）：形状分得开', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(AddRuleInline)));
    ShapeDecoration capsule(String key) => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DecoratedBox)))
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .single;
    // 全圆的胶囊：「添加」深蓝，「取消」面板色
    expect(capsule('rule-confirm').shape, isA<StadiumBorder>());
    expect(capsule('rule-confirm').color, tone.sel);
    expect(capsule('rule-cancel').shape, isA<StadiumBorder>());
    expect(capsule('rule-cancel').color, tone.card);

    final cancel = tester.getRect(find.byKey(const ValueKey('rule-cancel')));
    final confirm = tester.getRect(find.byKey(const ValueKey('rule-confirm')));
    final target = tester.getRect(find.byKey(const ValueKey('rule-target')));
    expect(cancel.height, 48);
    expect(confirm.height, 48);
    // 两颗各占一半，中间的缝 8；和上面的拼块之间也是 8（拼块之间是 4）
    expect(confirm.left - cancel.right, 8);
    expect(cancel.width, closeTo(confirm.width, 0.5));
    expect(cancel.top - target.bottom, 8);
  });

  testWidgets('去向三格是这一组拼块的最后一行：下边是这一组的收尾圆角（左下、右下是大圆角，中间和上边是小的）', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(AddRuleInline)));
    // 三格各自的底：按从左到右取它们实际画出来的圆角
    final cells = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: find.byKey(const ValueKey('rule-target')), matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.color == tone.card)
        .map((d) => d.borderRadius! as BorderRadius)
        .toList();
    expect(cells, hasLength(3));
    const outer = Radius.circular(Tiles.outer), inner = Radius.circular(Tiles.inner);
    // 上边接着输入框：都是小圆角
    for (final r in cells) {
      expect(r.topLeft, inner);
      expect(r.topRight, inner);
    }
    // 下边是这一组的收尾：最左一格的左下、最右一格的右下是大圆角
    expect(cells.first.bottomLeft, outer);
    expect(cells.last.bottomRight, outer);
    expect(cells.first.bottomRight, inner);
    expect(cells[1].bottomLeft, inner);
    expect(cells[1].bottomRight, inner);
    expect(cells.last.bottomLeft, inner);
  });

  testWidgets('展开、收起时都告诉外面表单现在是开着还是收着', (tester) async {
    final seen = <bool>[];
    await pump(tester);
    await tester.pumpWidget(_app(onOpenChanged: seen.add));
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(seen, [true]);
    await tester.tap(find.byKey(const ValueKey('rule-cancel')));
    await tester.pumpAndSettle();
    expect(seen, [true, false]);
  });

  testWidgets('「取消」「添加」和去向三格的可点高度不小于 48', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    for (final label in [l10n.cancel, l10n.add, l10n.direct, l10n.block, l10n.ruleTargetProxy]) {
      final box = find.ancestor(of: find.text(label).last, matching: find.byType(Pressable)).first;
      expect(tester.getSize(box).height, greaterThanOrEqualTo(48), reason: label);
    }
  });

  testWidgets('规则类型一排：点了靠边露出一半的那一项，它滚到这一排的中间，整个看得见', (tester) async {
    tester.view.devicePixelRatio = 1;
    // 屏矮：整页能上下滚（表单比屏高）
    tester.view.physicalSize = const Size(390, 240);
    addTearDown(tester.view.reset);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final strip = find.byKey(const ValueKey('rule-types'));
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(page.maxScrollExtent, greaterThan(0));
    // 整页先往下滚一点（这一排还在屏幕里）：要是连整页一起滚，它会被拉回去
    page.jumpTo(20);
    await tester.pump();
    final top = tester.getTopLeft(strip).dy;
    final labels = find.descendant(of: strip, matching: find.byType(Text));
    // 右边被切掉的第一项：左边在屏幕里，右边出了屏幕
    Finder? cut;
    for (var i = 0; i < labels.evaluate().length; i++) {
      final one = labels.at(i);
      if (tester.getTopLeft(one).dx < 380 && tester.getTopRight(one).dx > 390) {
        cut = one;
        break;
      }
      if (tester.getTopLeft(one).dx >= 380) {
        // 没有正好被切的：用刚出屏幕的前一项（贴着右边）
        cut = labels.at(i - 1);
        break;
      }
    }
    expect(cut, isNotNull, reason: '规则类型放得下一屏，这条测试要换个宽度');
    final text = tester.widget<Text>(cut!).data!;
    await tester.tapAt(tester.getTopLeft(cut) + const Offset(4, 4));
    await tester.pumpAndSettle();
    final now = find.descendant(of: strip, matching: find.text(text));
    expect(tester.getTopLeft(now).dx, greaterThan(40));
    expect(tester.getTopRight(now).dx, lessThan(350));
    // 只横着滚这一排：整页不跟着上下动
    expect(tester.getTopLeft(strip).dy, top);
    expect(page.pixels, 20);
  });
}
