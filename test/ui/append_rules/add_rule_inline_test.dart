import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:drift/native.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/add_rule_inline.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 深蓝只留给「选中」，每页最多一个深蓝的动作。
Widget _app({ValueChanged<bool>? onOpenChanged, ValueChanged<AppendRuleEntry>? onAdded, RuleGroups? groups}) => MaterialApp(
  theme: lightTheme,
  localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
  supportedLocales: S.supportedLocales,
  locale: const Locale('zh'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AddRuleInline(
        profileId: null,
        joinBottom: false,
        onAdded: onAdded ?? (_) {},
        onOpenChanged: onOpenChanged,
        groups: groups,
      ),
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

  final typeRow = find.byKey(const ValueKey('rule-type'));

  Future<void> choose(WidgetTester tester, String type) async {
    await tester.tap(typeRow);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(type).last);
    await tester.tap(find.text(type).last);
    await tester.pumpAndSettle();
  }

  Finder typeText(String text) => find.descendant(of: typeRow, matching: find.text(text));

  Future<List<String>> submit(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    return [for (final r in sl<AppendRuleRepository>().globalRules()) '${r.ruleType}=${r.value}'];
  }

  group('匹配方式', () {
    testWidgets('自己选「域名关键字」时大写也存成小写：内核拿小写的域名来比', (tester) async {
      await pump(tester);
      await typeRule(tester, 'Example');
      await choose(tester, '域名关键字');
      expect(await submit(tester), ['domain_keyword=example']);
    });

    for (final (type, text) in [
      ('域名后缀', 'a.example.com, b.example.com'),
      ('域名后缀', 'a.example.com、b.example.com'),
      ('域名关键字', 'example one'),
      // 内核按字面比较，域名里没有星号
      ('域名关键字', '*example*'),
      ('域名后缀', '*.example.*'),
      // 内核只收「起:止」，端口超出 65535 时拒收整份配置
      ('端口范围', '1000'),
      ('端口范围', '1000:99999'),
      ('源端口范围', '1000:99999'),
      // 写错的正则内核编译不了，同样拒收整份配置
      ('域名正则表达式', '*.example.*'),
      ('域名正则表达式', '(example'),
    ]) {
      testWidgets('选了「$type」，填「$text」：报格式错误，不存', (tester) async {
        await pump(tester);
        await typeRule(tester, text);
        await choose(tester, type);
        expect(await submit(tester), isEmpty);
        expect(find.text('规则格式错误'), findsOneWidget);
      });
    }

    testWidgets('端口范围：「匹配方式」一行写填的范围，不写例子', (tester) async {
      await pump(tester);
      await typeRule(tester, '3000:4000');
      expect(typeText('端口范围 · 3000:4000'), findsOneWidget);
    });

    testWidgets('端口范围可以只写一头', (tester) async {
      await pump(tester);
      await typeRule(tester, ':2000');
      await choose(tester, '端口范围');
      expect(await submit(tester), ['port_range=:2000']);
    });

    testWidgets('跟着输入自动认，认出来的写在「匹配方式」一行，存下来的就是它', (tester) async {
      await pump(tester);
      await typeRule(tester, '');
      expect(typeText('自动识别'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('rule-value')), '443');
      await tester.pump();
      expect(typeText('端口 · 目标端口'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('rule-value')), 'example.com');
      await tester.pump();
      expect(typeText('域名后缀 · 含全部子域名'), findsOneWidget);
      expect(await submit(tester), ['domain_suffix=example.com']);
    });

    testWidgets('粘贴的是网址：只存域名，存之前就写出来', (tester) async {
      await pump(tester);
      await typeRule(tester, 'https://www.example.com/a?b=c');
      expect(typeText('域名后缀 · www.example.com'), findsOneWidget);
      expect(await submit(tester), ['domain_suffix=www.example.com']);
    });

    testWidgets('自己选了类型：不再跟着输入变，原样存', (tester) async {
      await pump(tester);
      await typeRule(tester, 'example.com');
      await choose(tester, '完整域名');
      await tester.enterText(find.byKey(const ValueKey('rule-value')), 'www.example.com');
      await tester.pump();
      expect(typeText('完整域名 · 只有这一个域名'), findsOneWidget);
      expect(await submit(tester), ['domain=www.example.com']);
    });

    testWidgets('认不出：写「请选择」；直接添加会报原因，不存；选了类型就能存', (tester) async {
      await pump(tester);
      await typeRule(tester, r'^stun\..+');
      expect(typeText('请选择'), findsOneWidget);
      expect(await submit(tester), isEmpty);
      expect(find.text('请选择匹配方式'), findsOneWidget);
      await choose(tester, '域名正则表达式');
      expect(find.text('请选择匹配方式'), findsNothing);
      expect(await submit(tester), [r'domain_regex=^stun\..+']);
    });

    testWidgets('面板里选中的一项多一个勾：一行放得下的说明仍是一行', (tester) async {
      tester.view.physicalSize = const Size(411, 914) * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      await pump(tester);
      await typeRule(tester, 'com.example.player');
      await tester.tap(typeRow);
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(AddRuleInline)));
      final note = find.text(l10n.ruleDescPackageName);
      expect(tester.getSize(note).height, tester.getSize(find.text('含全部子域名')).height);
      expect(tester.getCenter(note).dy, closeTo(tester.getCenter(find.text('包名')).dy, 1));
    });

    testWidgets('内核的正则能写 `(?i)` 这样的标志：照样能存', (tester) async {
      await pump(tester);
      await typeRule(tester, '(?i)example');
      await choose(tester, '域名正则表达式');
      expect(await submit(tester), ['domain_regex=(?i)example']);
    });

    testWidgets('面板里按网站、应用、地址、来源分组，每种写一句怎么匹配', (tester) async {
      await pump(tester);
      await typeRule(tester, 'example.com');
      await tester.tap(typeRow);
      await tester.pumpAndSettle();
      final order = ['网站', '域名后缀', '完整域名', '应用', '包名', '地址', '端口', '来源', '源端口'];
      final tops = [for (final text in order) tester.getTopLeft(find.text(text)).dy];
      expect(tops, [...tops]..sort());
      expect(find.text('含全部子域名'), findsOneWidget);
      expect(find.text('进程名'), findsNothing);
    });

    testWidgets('点「×」取消以后再打开：内容和选过的类型都清掉', (tester) async {
      await pump(tester);
      await typeRule(tester, 'example.com');
      await choose(tester, '完整域名');
      await tester.tap(find.byKey(const ValueKey('rule-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('rule-value'))).controller!.text, isEmpty);
      expect(typeText('自动识别'), findsOneWidget);
    });
  });

  group('自己选了匹配方式以后存下来的内容', () {
    const url = 'https://www.example.com/a?b=c';
    for (final (text, type, saved) in [
      (url, '域名后缀', 'domain_suffix=www.example.com'),
      (url, '完整域名', 'domain=www.example.com'),
      (url, '域名关键字', 'domain_keyword=www.example.com'),
      ('*.example.com', '域名后缀', 'domain_suffix=example.com'),
      ('http://192.0.2.1:8080/', 'IP 地址 / CIDR 网段', 'ip_cidr=192.0.2.1'),
      ('http://192.0.2.1:8080/', '源 IP 地址 / CIDR 网段', 'source_ip_cidr=192.0.2.1'),
      ('.cn', '域名后缀', 'domain_suffix=cn'),
      ('1000-2000', '端口范围', 'port_range=1000:2000'),
      ('1000-2000', '源端口范围', 'source_port_range=1000:2000'),
    ]) {
      testWidgets('「$text」选「$type」：存认出来的值，「匹配方式」一行写的也是它', (tester) async {
        await pump(tester);
        await typeRule(tester, text);
        await choose(tester, type);
        final shown = typeText('$type · ${saved.split('=').last}').evaluate().length;
        expect(await submit(tester), [saved]);
        expect(shown, 1, reason: '「匹配方式」一行写的不是存下来的值');
      });
    }

    testWidgets('先选「完整域名」再粘贴网址；又换成另一个网址：存后一个的域名', (tester) async {
      await pump(tester);
      await typeRule(tester, '');
      await choose(tester, '完整域名');
      await tester.enterText(find.byKey(const ValueKey('rule-value')), url);
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('rule-value')), 'https://cdn.example.org/b');
      await tester.pump();
      expect(await submit(tester), ['domain=cdn.example.org']);
    });

    testWidgets('先选「完整域名」再粘贴网址：只存域名', (tester) async {
      await pump(tester);
      await typeRule(tester, '');
      await choose(tester, '完整域名');
      await tester.enterText(find.byKey(const ValueKey('rule-value')), url);
      await tester.pump();
      expect(await submit(tester), ['domain=www.example.com']);
    });

    for (final (text, type, saved) in [
      ('com.Example.App', '域名关键字', 'domain_keyword=com.example.app'),
      ('com.Example.App', '域名后缀', 'domain_suffix=com.example.app'),
      ('com.Example.App', '完整域名', 'domain=com.example.app'),
      ('Example', '域名后缀', 'domain_suffix=example'),
      // 开头的点是关键字的一部分：去掉会多匹配很多域名
      ('.cn', '域名关键字', 'domain_keyword=.cn'),
    ]) {
      testWidgets('「$text」选「$type」：按域名匹配，存小写', (tester) async {
        await pump(tester);
        await typeRule(tester, text);
        await choose(tester, type);
        expect(await submit(tester), [saved]);
      });
    }

    for (final (text, type, saved) in [
      ('example.com/path', '域名正则表达式', 'domain_regex=example.com/path'),
      ('tv.Example.App', '包名', 'package_name=tv.Example.App'),
      ('^.*example', '域名正则表达式', 'domain_regex=^.*example'),
      (r'^CDN\D+\.example', '域名正则表达式', r'domain_regex=^CDN\D+\.example'),
    ]) {
      testWidgets('「$text」选「$type」：不是同一种内容，原样存', (tester) async {
        await pump(tester);
        await typeRule(tester, text);
        await choose(tester, type);
        expect(await submit(tester), [saved]);
      });
    }
  });

  group('取消以后是一张新的表单', () {
    Future<void> tapTarget(WidgetTester tester, String label) async {
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('rule-target')), matching: find.text(label)));
      await tester.pumpAndSettle();
    }

    Future<void> cancelAndReopen(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('rule-cancel')));
      await tester.pumpAndSettle();
      await typeRule(tester, 'example.com');
    }

    List<String> targets() => [for (final r in sl<AppendRuleRepository>().globalRules()) r.target];

    testWidgets('选过「阻断」再取消：再打开时去向是「直连」', (tester) async {
      await pump(tester);
      final l10n = S.of(tester.element(find.byType(AddRuleInline)));
      await typeRule(tester, 'example.com');
      await tapTarget(tester, l10n.block);
      await cancelAndReopen(tester);
      await submit(tester);
      expect(targets(), ['direct']);
    });

    testWidgets('选过代理组再取消：再打开时选「代理」是默认代理组', (tester) async {
      await pump(tester);
      await tester.pumpWidget(_app(groups: const RuleGroups(defaultGroup: 'group-a', others: ['group-b'])));
      final l10n = S.of(tester.element(find.byType(AddRuleInline)));
      await typeRule(tester, 'example.com');
      await tapTarget(tester, l10n.ruleTargetProxy);
      await tester.tap(find.byKey(const ValueKey('rule-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('group-b').last);
      await tester.pumpAndSettle();
      await cancelAndReopen(tester);
      await tapTarget(tester, l10n.ruleTargetProxy);
      await submit(tester);
      expect(targets(), ['match']);
    });
  });

  testWidgets('存下以后收起的过程里，去向仍是刚才选的那一格', (tester) async {
    await pump(tester);
    await typeRule(tester, 'example.com');
    final target = find.byKey(const ValueKey('rule-target'));
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    await tester.tap(find.descendant(of: target, matching: find.text(l10n.block)));
    await tester.pumpAndSettle();
    int selected() => (tester.widget(target) as SlideGrid).selected;
    final before = selected();
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(sl<AppendRuleRepository>().globalRules().map((r) => r.target), ['reject']);
    expect(selected(), before);
  });

  testWidgets('存下以后、收起的动画还没走完，在「添加」上又按了一次回车：只有一条', (tester) async {
    await pump(tester);
    await typeRule(tester, 'example.com');
    bool onConfirm() {
      var found = false;
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
        found = e.widget.key == const ValueKey('rule-confirm');
        return !found;
      });
      return found;
    }

    for (var i = 0; i < 12 && !onConfirm(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onConfirm(), isTrue, reason: '焦点没有移到「添加」上');

    Future<void> enter() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }

    await enter();
    await tester.pump(const Duration(milliseconds: 50));
    expect(sl<AppendRuleRepository>().globalRules(), hasLength(1));
    expect(find.byKey(const ValueKey('rule-confirm')), findsOneWidget, reason: '收起的动画已经走完');
    await enter();
    expect(sl<AppendRuleRepository>().globalRules(), hasLength(1), reason: '一次填写存了两条');
    await tester.pumpAndSettle();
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
    // 圆角和这一块自己的一样（这一组的第一块：上边是大圆角）
    expect(
      tester.widget<FieldFrame>(frame).radius,
      const BorderRadius.vertical(top: Radius.circular(Tiles.outer), bottom: Radius.circular(Tiles.inner)),
    );
    expect(tester.widget<FieldFrame>(frame).error, isFalse);

    // 空着就点「添加」：不合规
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.pump();
    expect(tester.widget<FieldFrame>(frame).error, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('「添加」是胶囊（动作）、占满一行，上面的去向三格是拼块（选中）：形状分得开', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(AddRuleInline)));
    ShapeDecoration capsule(String key) => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DecoratedBox)))
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .single;
    expect(capsule('rule-confirm').shape, isA<StadiumBorder>());
    expect(capsule('rule-confirm').color, tone.sel);

    final confirm = tester.getRect(find.byKey(const ValueKey('rule-confirm')));
    final target = tester.getRect(find.byKey(const ValueKey('rule-target')));
    expect(confirm.height, 48);
    expect(confirm.width, target.width);
    // 和上面的拼块之间是 8（拼块之间是 4）
    expect(confirm.top - target.bottom, 8);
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

  testWidgets('「×」「添加」「匹配方式」和去向三格的可点高度不小于 48', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    expect(tester.getSize(find.byKey(const ValueKey('rule-cancel'))).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byKey(const ValueKey('rule-cancel'))).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(typeRow).height, greaterThanOrEqualTo(48));
    for (final label in [l10n.add, l10n.direct, l10n.block, l10n.ruleTargetProxy]) {
      final box = find.ancestor(of: find.text(label).last, matching: find.byType(Pressable)).first;
      expect(tester.getSize(box).height, greaterThanOrEqualTo(48), reason: label);
    }
  });

  testWidgets('点开时第一行的高度不变，下面的内容不跳', (tester) async {
    await pump(tester);
    final closed = tester.getSize(find.byKey(const ValueKey('add-rule'))).height;
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FieldFrame)).height, closed);
  });
}
