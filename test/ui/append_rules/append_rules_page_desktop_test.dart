import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'package:clash_sing_app/src/blocs/append_rules/rule_applier.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_table.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_tool_row.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart' show PageTitle;
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart' show kDesktopTextScale;
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart' show SegmentCell;
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:clash_sing_app/src/ui/widgets/pixel_border.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/menu_semantics.dart';

/// 鼠标操作的平台上的规则页：上面一行常驻的工具行（内容、匹配方式、去向、添加），下面是表格。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
  final both = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  var merges = 0;
  final opened = <AppDatabase>[];
  late AppendRuleRepository rules;
  late ProfileCubit profile;
  late _Settings settings;

  setUpAll(() async {
    // 拉丁字母和数字按真的字体量宽度
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    loadedDefaultRules = null;
    merges = 0;
    RuleApplier.debugMergeOnly = () async => merges++;
  });
  tearDown(() async {
    RuleApplier.debugMergeOnly = null;
    sl.reset();
    for (final db in opened) {
      await db.close();
    }
    opened.clear();
  });

  /// 打开规则页。[seed] 是先加好的规则：（类型，值，去向）；[groups] 是订阅里的代理组。
  Future<void> pump(
    WidgetTester tester, {
    List<(String, String, String)> seed = const [],
    List<String>? groups,
    List<Map<String, Object>> builtIn = const [],
    Size size = const Size(640, 668),
    bool inShell = true,
    double textScale = 1,
    Locale locale = const Locale('zh'),
    String name = '示例订阅',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final items = SubscriptionItemCubit();
    addTearDown(items.close);
    int? id;
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('append_rules_desktop_test');
      mockPathProviderChannel(tmp.path);
      final db = AppDatabase(NativeDatabase.memory());
      opened.add(db);
      final profiles = ProfileRepository(db: db, pathOf: testProfilePathOf(tmp.path));
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      if (groups != null) {
        id = await profiles.addProfile(
          entry: ProfileEntry(id: 0, userOrder: 0, name: name, url: 'https://example.com/sub'),
          configJson: jsonEncode({
            'dns': <String, dynamic>{},
            'inbounds': <dynamic>[],
            'outbounds': [
              for (final g in groups)
                {
                  'type': 'selector',
                  'tag': g,
                  'outbounds': ['direct'],
                },
              {'type': 'direct', 'tag': 'direct'},
            ],
            'route': {'final': groups.first, 'rules': builtIn},
          }),
        );
        await items.ensureLoaded(id!);
        await appDefaultRules();
      }
      for (final (type, value, target) in seed) {
        await rules.add(profileId: id, target: target, ruleType: type, value: value);
      }
    });
    final vpn = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpn.close);
    profile = _Profile(vpnBloc: vpn, initialProfileId: id ?? 1);
    addTearDown(profile.close);
    settings = _Settings();
    addTearDown(settings.close);
    sl.registerSingleton<ProfileCubit>(profile);
    sl.registerSingleton<SubscriptionItemCubit>(items);
    final page = AppendRulesPage(profileId: id, inShell: inShell);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<GlobalSettingsCubit>.value(value: settings),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: inShell ? DesktopShellScope(child: Material(child: page)) : page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 等写库做完。
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pumpAndSettle();
    }
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  final input = key('rule-value');

  /// 点「添加」。先走一帧：刚输入的内容让这颗键能点了。
  Future<void> add(WidgetTester tester) async {
    await tester.pump();
    await tester.tap(key('rule-confirm'));
  }
  TextEditingController text(WidgetTester tester) => tester.widget<TextField>(input).controller!;
  List<String> stored({int? profileId}) => [
    for (final r in profileId == null ? rules.globalRules() : rules.rulesOf(profileId))
      '${r.ruleType}=${r.value}>${r.target}',
  ];
  Finder inside(String k, String t) => find.descendant(of: key(k), matching: find.text(t));
  Finder row(String value) => find.ancestor(
    of: find.text(value),
    matching: find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('user-rule-');
    }),
  );

  Future<void> pick(WidgetTester tester, String button, String item) async {
    await tester.tap(key(button));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(item).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  Future<void> openTarget(WidgetTester tester, String value) async {
    await tester.tap(find.descendant(of: row(value), matching: key('rule-row-target')));
    await tester.pumpAndSettle();
  }

  Future<TestGesture> hover(WidgetTester tester, Finder at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(at));
    await tester.pumpAndSettle();
    return mouse;
  }

  Future<void> clickWith(WidgetTester tester, LogicalKeyboardKey held, Finder at) async {
    await tester.sendKeyDownEvent(held);
    await tester.tap(at);
    await tester.sendKeyUpEvent(held);
    await tester.pumpAndSettle();
  }

  const three = [
    ('domain_suffix', 'a.example.com', 'direct'),
    ('domain_suffix', 'b.example.com', 'direct'),
    ('domain_suffix', 'c.example.com', 'reject'),
  ];


  group('工具行', () {
  testWidgets('填到一半换范围：填的内容、匹配方式还在，加到换过去的那一层；去向里的代理组换回默认', (tester) async {
    await pump(tester, groups: ['节点选择', '备用组']);
    await tester.enterText(input, 'example');
    await tester.pump();
    await pick(tester, 'rule-type', '域名关键字');
    await pick(tester, 'rule-target', '备用组');

    await tester.tap(inside('rule-scope', '全局规则'));
    await settle(tester);
    expect(text(tester).text, 'example');
    await add(tester);
    await settle(tester);
    expect(stored(), ['domain_keyword=example>match']);
    expect(stored(profileId: 1), isEmpty);
  }, variant: windows);

  testWidgets('在侧栏的框架里：标题是「规则」，和侧栏那一项同一个词', (tester) async {
    await pump(tester);
    expect(find.text('规则'), findsOneWidget);
    expect(find.text('附加规则'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: both);

  testWidgets('「类型」「目标」两个下拉框和输入框一样，外面有一圈 1 宽的灰线', (tester) async {
    await pump(tester);
    for (final name in ['rule-type', 'rule-target']) {
      final box = tester.widget<PixelBorder>(find.descendant(of: key(name), matching: find.byType(PixelBorder)));
      final side = ((box.decoration as BoxDecoration).border! as Border).top;
      expect(side.width, 1, reason: name);
      expect(side.color, DesktopLook.fieldLine(AppTone.of(tester.element(key(name)))), reason: name);
    }
    await tester.pumpWidget(const SizedBox());
  }, variant: both);

  testWidgets('字重：规则内容、目标和输入框里的字是常规字重', (tester) async {
    await pump(tester, seed: three);
    TextStyle? styleOf(Finder f) => tester.renderObject<RenderParagraph>(f).text.style;
    expect(styleOf(find.text('a.example.com'))?.fontWeight, FontWeight.w400);
    expect(styleOf(find.descendant(of: row('a.example.com'), matching: find.text('直连')))?.fontWeight, FontWeight.w400);
    expect(tester.widget<TextField>(input).style?.fontWeight, FontWeight.w400);
    await tester.pumpWidget(const SizedBox());
  }, variant: both);

  testWidgets('两层规则的切换旁边写着先后', (tester) async {
    const note = '排在订阅自带规则前面，先匹配的先生效';
    await pump(tester, groups: ['节点选择']);
    final text = tester.getRect(find.text(note));
    final scope = tester.getRect(find.byKey(const ValueKey('rule-scope')));
    expect(text.left, greaterThan(scope.right));
    expect(text.center.dy, closeTo(scope.center.dy, 4));
    await tester.pumpWidget(const SizedBox());
  }, variant: both);

  // 有几个订阅时要知道「本订阅」是哪一个
  for (final (size, scale, label) in [(const Size(900, 668), 1.0, '同一排时右边停在'), (const Size(446, 568), 1.5, '写到下一行时左边从')]) {
    testWidgets('先后说明和别的字对齐：$label字的边线', (tester) async {
      await pump(tester, groups: ['节点选择'], size: size, textScale: scale);
      final note = tester.getRect(find.text('排在订阅自带规则前面，先匹配的先生效'));
      if (scale == 1) {
        expect(note.right, closeTo(size.width - DesktopLook.textEdge, 0.5));
      } else {
        expect(note.left, closeTo(DesktopLook.textEdge, 0.5));
      }
      await tester.pumpWidget(const SizedBox());
    }, variant: both);
  }

  testWidgets('「本订阅规则」带着当前订阅的名字', (tester) async {
    await pump(tester, groups: ['节点选择']);
    expect(inside('rule-scope', '本订阅规则 · 示例订阅'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: windows);

  for (final (locale, size, scale) in const [
    (Locale('zh'), Size(640, 668), 1.0),
    (Locale('zh'), Size(446, 568), 1.5),
    (Locale('en'), Size(446, 568), 1.0),
    (Locale('en'), Size(446, 568), 1.5),
  ]) {
    testWidgets('订阅名太长：截断，不溢出；鼠标停上去看得到全名（$locale，${size.width} 宽，$scale 倍字号）', (tester) async {
      final long = '示例订阅' * 16;
      await pump(tester, groups: ['节点选择'], name: long, size: size, textScale: scale, locale: locale);
      expect(tester.takeException(), isNull);
      final label = find.descendant(of: key('rule-scope'), matching: find.textContaining(long));
      expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines, isTrue);
      expect(tester.getRect(key('rule-scope')).right, lessThanOrEqualTo(size.width));
      // 先后说明仍是完整的
      final note = find.textContaining(locale.languageCode == 'en' ? 'first match wins' : '先匹配的先生效');
      expect(tester.renderObject<RenderParagraph>(note).didExceedMaxLines, isFalse);
      await hover(tester, label);
      await tester.pump(const Duration(seconds: 1));
      final prefix = locale.languageCode == 'en' ? 'Subscription rules' : '本订阅规则';
      expect(find.byWidgetPredicate((w) => w is Tooltip && w.message == '$prefix · $long'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, variant: windows);
  }

  testWidgets('最窄的窗口：英文的先后说明写得全', (tester) async {
    await pump(tester, groups: ['节点选择'], size: const Size(446, 568), locale: const Locale('en'));
    final note = find.textContaining('first match wins');
    expect(tester.renderObject<RenderParagraph>(note).didExceedMaxLines, isFalse);
    await tester.pumpWidget(const SizedBox());
  }, variant: windows);

  // 英文的标签叫「Subscription rules」：说明里写的是订阅自带的那些规则，不能读成排在这个标签前面
  testWidgets('英文：先后说明写的是订阅自带的规则', (tester) async {
    await pump(tester, groups: ['节点选择'], locale: const Locale('en'));
    expect(find.text("Apply before the subscription’s built-in rules; first match wins"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: windows);

  for (final locale in const [Locale('zh'), Locale('en')]) {
    // 窗口 520 宽时内容区是 446
    testWidgets('两层规则的切换旁边放不下说明时写到下一行（最窄、1.5 倍字号，$locale）', (tester) async {
      await pump(tester, groups: ['节点选择'], size: const Size(446, 568), textScale: 1.5, locale: locale);
      expect(tester.takeException(), isNull);
      final note = find.textContaining(locale.languageCode == 'en' ? 'first match wins' : '先匹配的先生效');
      expect(tester.getRect(note).top, greaterThan(tester.getRect(find.byKey(const ValueKey('rule-scope'))).center.dy));
      await tester.pumpWidget(const SizedBox());
    }, variant: both);
  }

  testWidgets('一直在：输入、按回车就加好；内容清空，光标留着，可以接着加下一条', (tester) async {
      await pump(tester);
      expect(key('add-rule'), findsNothing);
      await tester.tap(input);
      await tester.enterText(input, 'https://www.example.com/a');
      await tester.pumpAndSettle();
      // 认出来的匹配方式和实际匹配的内容，加之前就写出来
      expect(inside('rule-type', '域名后缀'), findsOneWidget);
      expect(find.textContaining('按 www.example.com 匹配 · 含全部子域名'), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(stored(), ['domain_suffix=www.example.com>direct']);
      expect(merges, 1);
      expect(text(tester).text, isEmpty);
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
      expect(row('www.example.com'), findsOneWidget);

      await tester.enterText(input, '8080');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(stored(), ['domain_suffix=www.example.com>direct', 'port=8080>direct']);
    }, variant: both);

    testWidgets('选过的去向留给下一条；匹配方式回到自动识别', (tester) async {
      await pump(tester);
      await pick(tester, 'rule-target', '阻断');
      await pick(tester, 'rule-type', '域名关键字');
      await tester.enterText(input, 'adservice');
      await add(tester);
      await settle(tester);
      expect(stored(), ['domain_keyword=adservice>reject']);
      expect(inside('rule-target', '阻断'), findsOneWidget);
      expect(inside('rule-type', '自动识别'), findsOneWidget);
    }, variant: windows);

    testWidgets('选过匹配方式以后还能换回「自动识别」', (tester) async {
      await pump(tester);
      await tester.enterText(input, 'example.com');
      await pick(tester, 'rule-type', '完整域名');
      expect(inside('rule-type', '完整域名'), findsOneWidget);
      await pick(tester, 'rule-type', '自动识别');
      expect(inside('rule-type', '域名后缀'), findsOneWidget);
    }, variant: windows);

    testWidgets('没填、认不出、格式不对：红框，下面写原因，不存；改了内容红框就撤掉', (tester) async {
      await pump(tester);
      FieldFrame frame() => tester.widget(find.ancestor(of: input, matching: find.byType(FieldFrame)));
      // 没填时「添加」不能点：按回车
      await tester.tap(input);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(frame().error, isTrue);
      expect(inside('rule-hint', '请输入规则'), findsOneWidget);

      await tester.enterText(input, '999999');
      await tester.pumpAndSettle();
      expect(frame().error, isFalse);
      await add(tester);
      await tester.pumpAndSettle();
      expect(inside('rule-hint', '认不出这是什么，选一个匹配方式'), findsOneWidget);

      await pick(tester, 'rule-type', '端口');
      await add(tester);
      await tester.pumpAndSettle();
      expect(frame().error, isTrue);
      expect(inside('rule-hint', '规则格式错误'), findsOneWidget);
      expect(stored(), isEmpty);
    }, variant: windows);

    // 认不出时要改的是匹配方式，不是内容：红框、抖动和焦点都给匹配方式
    testWidgets('认不出内容：红框画在匹配方式上，它抖一下、拿到焦点；内容框不红不抖；选了匹配方式红框撤掉', (tester) async {
      await pump(tester);
      FieldFrame frame() => tester.widget(find.ancestor(of: input, matching: find.byType(FieldFrame)));
      bool typeError() => find
          .descendant(
            of: key('rule-type'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is PixelBorder &&
                  ((w.decoration as BoxDecoration).border! as Border).top.color ==
                      AppTone.of(tester.element(input)).bad,
            ),
          )
          .evaluate()
          .isNotEmpty;
      bool focusedIn(Finder f) {
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused == null) return false;
        final target = tester.element(f);
        var found = focused == target;
        focused.visitAncestorElements((e) => !(found = e == target));
        return found;
      }

      await tester.enterText(input, '999999');
      await tester.pumpAndSettle();
      // 加之前说明里就写为什么
      expect(inside('rule-hint', '认不出这是什么，选一个匹配方式'), findsOneWidget);
      final inputX = tester.getTopLeft(input).dx;
      final typeX = tester.getTopLeft(key('rule-type')).dx;
      await add(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.getTopLeft(input).dx, inputX);
      expect(tester.getTopLeft(key('rule-type')).dx, isNot(typeX));
      await tester.pumpAndSettle();
      expect(frame().error, isFalse);
      expect(typeError(), isTrue);
      expect(focusedIn(key('rule-type')), isTrue);
      expect(inside('rule-hint', '认不出这是什么，选一个匹配方式'), findsOneWidget);
      expect(stored(), isEmpty);

      await pick(tester, 'rule-type', '端口');
      expect(typeError(), isFalse);
    }, variant: windows);

    testWidgets('认不出内容、匹配方式拿到键盘焦点时：框仍是红的，不被深蓝的焦点框盖住', (tester) async {
      await pump(tester);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      final tone = AppTone.of(tester.element(input));
      Set<Color> frameColors() => {
        for (final box in tester.widgetList<DecoratedBox>(
          find.descendant(of: key('rule-type'), matching: find.byType(DecoratedBox)),
        ))
          if (box.position == DecorationPosition.foreground &&
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).border is Border)
            ((box.decoration as BoxDecoration).border! as Border).top.color,
      };

      await tester.enterText(input, '999999');
      await add(tester);
      await tester.pumpAndSettle();
      expect(frameColors(), isNotEmpty);
      expect(frameColors(), {tone.bad});
    }, variant: windows);

    for (final (locale, reason) in const [
      (Locale('en'), "Can’t tell what this is. Choose how to match it."),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '認不出這是什麼，選一個匹配方式'),
    ]) {
      testWidgets('认不出内容的原因（$locale）', (tester) async {
        await pump(tester, locale: locale);
        await tester.enterText(input, '999999');
        await add(tester);
        await tester.pumpAndSettle();
        expect(inside('rule-hint', reason), findsOneWidget);
      }, variant: windows);
    }

    testWidgets('没填时说明里写按哪个键添加：Windows 写 Enter', (tester) async {
      await pump(tester);
      expect(inside('rule-hint', '按 Enter 添加。可以直接粘贴网址。'), findsOneWidget);
    }, variant: windows);

    testWidgets('没填时说明里写按哪个键添加：macOS 写 Return', (tester) async {
      await pump(tester);
      expect(inside('rule-hint', '按 Return 添加。可以直接粘贴网址。'), findsOneWidget);
    }, variant: macOS);

    testWidgets('下面那一行说明一直占着位置：内容怎么变，表格都不动', (tester) async {
      await pump(tester, seed: three);
      double top() => tester.getTopLeft(row('a.example.com')).dy;
      final before = top();
      await tester.enterText(input, 'example.com');
      await tester.pumpAndSettle();
      expect(top(), before);
      await tester.enterText(input, '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(inside('rule-hint', '请输入规则'), findsOneWidget);
      expect(top(), before);
    }, variant: windows);

    testWidgets('Esc：有内容先清空，没内容了再把焦点放掉', (tester) async {
      await pump(tester);
      await tester.tap(input);
      await tester.enterText(input, 'example.com');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(text(tester).text, isEmpty);
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    }, variant: windows);

    testWidgets('窗口够宽是一行，窄了折成两行', (tester) async {
      await pump(tester, seed: three);
      double y(String k) => tester.getCenter(key(k)).dy;
      expect(y('rule-type'), y('rule-confirm'));
      expect(y('rule-target'), y('rule-confirm'));
      for (final size in const [Size(448, 568), Size(640, 668), Size(1320, 784)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
      }
      tester.view.physicalSize = const Size(448, 568);
      await tester.pumpAndSettle();
      expect(y('rule-type'), greaterThan(tester.getCenter(input).dy));
      expect(y('rule-target'), y('rule-type'));
      expect(y('rule-confirm'), y('rule-type'));
    }, variant: windows);

    testWidgets('1.5 倍字号、最窄的窗口不溢出', (tester) async {
      await pump(tester, seed: three, size: const Size(448, 568), textScale: 1.5);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('说明里认出的内容和匹配方式的解释用「 · 」隔开：英文里逗号后面不会跟着大写', (tester) async {
      await pump(tester, locale: const Locale('en'));
      await tester.enterText(input, 'www.example.com');
      await tester.pumpAndSettle();
      final hint = tester.widget<Text>(find.descendant(of: key('rule-hint'), matching: find.byType(Text)));
      expect(hint.textSpan!.toPlainText(), 'Matches www.example.com · Includes all subdomains');
    }, variant: windows);

    testWidgets('英文：没填时匹配方式那一格是一个短词', (tester) async {
      await pump(tester, locale: const Locale('en'));
      expect(inside('rule-type', 'Auto-detect'), findsOneWidget);
    }, variant: windows);

    testWidgets('没内容时「添加」不是深蓝；有内容才是；有改动等着重新连接时让给「重新连接」', (tester) async {
      await pump(tester);
      final tone = AppTone.of(tester.element(input));
      Color fill() => tester
          .widgetList<DecoratedBox>(find.descendant(of: key('rule-confirm'), matching: find.byType(DecoratedBox)))
          .map((b) => b.decoration)
          .whereType<ShapeDecoration>()
          .single
          .color!;
      expect(fill(), isNot(tone.sel));
      await tester.enterText(input, 'example.com');
      await tester.pumpAndSettle();
      expect(fill(), tone.sel);
      RuleApplier.of(profile, null).pending.value = true;
      await tester.pumpAndSettle();
      expect(fill(), isNot(tone.sel));
    }, variant: windows);
  });

  group('按程序的规则', () {
    late _FakePicker picker;
    setUp(() {
      final old = FilePickerPlatform.instance;
      picker = _FakePicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = old);
    });
    final button = key('pick-program');

    testWidgets('「选择程序」按类型填文件名或完整路径，取消时不改', (tester) async {
      await pump(tester);
      await pick(tester, 'rule-type', '进程名');
      picker.path = r'C:\Program Files\Example\example.exe';
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(picker.extensions, ['exe']);
      // 不给标题时系统的选择框写英文
      expect(picker.title, '选择程序');
      // 选择框开着时不能回到窗口里切换类型
      expect(picker.locksWindow, isTrue);
      expect(text(tester).text, 'example.exe');
      // 接着打字是接在后面
      expect(text(tester).selection.baseOffset, 11);

      await pick(tester, 'rule-type', '进程路径');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(text(tester).text, r'C:\Program Files\Example\example.exe');
      picker.path = null;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(text(tester).text, r'C:\Program Files\Example\example.exe');

      // 换成「进程名」：只留文件名，不用重选（粘贴来的路径可能带着引号）
      await tester.enterText(input, r'"C:\Program Files\Example\example.exe"');
      await pick(tester, 'rule-type', '进程名');
      expect(text(tester).text, 'example.exe');
      await pick(tester, 'rule-type', '完整域名');
      expect(button, findsNothing);
    }, variant: windows);

    testWidgets('双击「选择程序」只开一个选择框，关掉后还能再开', (tester) async {
      picker.showing = Completer<void>();
      await pump(tester);
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      expect(picker.opened, 1);
      picker.showing!.complete();
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(picker.opened, 2);
    }, variant: windows);

    testWidgets('没选类型时也能「选择程序」，认成进程名；填了别的内容就不出这个按钮', (tester) async {
      picker.path = r'C:\Program Files\Example\example.exe';
      await pump(tester);
      await tester.enterText(input, 'example.com');
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      await tester.enterText(input, '');
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(inside('rule-type', '进程名'), findsOneWidget);
      await add(tester);
      await settle(tester);
      expect(stored(), ['process_name=example.exe>direct']);
    }, variant: windows);

    testWidgets('Linux：没有「选择程序」；进程路径带着终端的反斜杠转义，换成「进程名」时是程序真正的名字', (tester) async {
      await pump(tester);
      expect(button, findsNothing);
      await pick(tester, 'rule-type', '进程路径');
      expect(button, findsNothing);
      await tester.enterText(input, r'/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome');
      await pick(tester, 'rule-type', '进程名');
      expect(text(tester).text, 'Google Chrome');
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('macOS：沙盒不支持进程规则，不展示选择程序及应用分组，占位不含进程路径，粘贴路径不识别为进程规则', (tester) async {
      await pump(tester);
      expect(button, findsNothing);
      expect((tester.widget<TextField>(input).decoration!.hint! as FieldHint).text, '域名、IP 或端口');

      await tester.tap(key('rule-type'));
      await tester.pumpAndSettle();
      for (final label in ['应用', '进程名', '进程路径', '包名']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.enterText(input, '/Applications/Example.app/Contents/MacOS/Example');
      await tester.pumpAndSettle();
      expect(inside('rule-hint', '认不出这是什么，选一个匹配方式'), findsOneWidget);
    }, variant: macOS);

    testWidgets('保存：去引号、补 .exe；只有一对引号按没填处理；进程路径只写了文件名报格式错误', (tester) async {
      await pump(tester);
      await pick(tester, 'rule-type', '进程名');
      await tester.enterText(input, '""');
      await add(tester);
      await settle(tester);
      expect(inside('rule-hint', '请输入规则'), findsOneWidget);
      await pick(tester, 'rule-type', '进程路径');
      await tester.enterText(input, 'example.exe');
      await add(tester);
      await settle(tester);
      expect(inside('rule-hint', '规则格式错误'), findsOneWidget);
      expect(stored(), isEmpty);
      await pick(tester, 'rule-type', '进程名');
      await tester.enterText(input, ' "example" ');
      await add(tester);
      await settle(tester);
      expect(stored(), ['process_name=example.exe>direct']);
    }, variant: windows);

    testWidgets('系统代理模式：写明只对使用系统代理的程序有效；TUN 模式和别的类型不写', (tester) async {
      await pump(tester);
      final note = find.textContaining('只对使用系统代理的程序有效');
      settings.use(ProxyMode.tun);
      await tester.enterText(input, 'example.exe');
      await tester.pumpAndSettle();
      expect(note, findsNothing);
      settings.use(ProxyMode.systemProxy);
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      await tester.enterText(input, 'example.com');
      await tester.pumpAndSettle();
      expect(note, findsNothing);
    }, variant: windows);
  });

  group('表格', () {
    testWidgets('一条一行：内容、匹配方式、去向各在自己的一列', (tester) async {
      await pump(tester, seed: three);
      double x(Finder f) => tester.getTopLeft(f).dx;
      final header = key('rules-header');
      for (final value in ['a.example.com', 'b.example.com']) {
        expect(x(find.text(value)), x(find.descendant(of: header, matching: find.text('内容'))));
        expect(
          x(find.descendant(of: row(value), matching: find.text('域名后缀'))),
          x(find.descendant(of: header, matching: find.text('匹配方式'))),
        );
        expect(
          x(find.descendant(of: row(value), matching: find.text('直连'))),
          x(find.descendant(of: header, matching: find.text('去向'))),
        );
      }
      expect(tester.getSize(row('a.example.com')).height, 42);
    }, variant: windows);

    testWidgets('点去向直接换，不用先展开；立即落库并生效一次', (tester) async {
      await pump(tester, seed: three);
      await openTarget(tester, 'b.example.com');
      await tester.tap(find.text('代理').last);
      await settle(tester);
      expect(stored(), [
        'domain_suffix=a.example.com>direct',
        'domain_suffix=b.example.com>match',
        'domain_suffix=c.example.com>reject',
      ]);
      expect(merges, 1);
      // 点去向不算点这一行：没有选中
      expect(key('rules-selection'), findsNothing);
    }, variant: both);

    testWidgets('选现在的那一项：不写库', (tester) async {
      await pump(tester, seed: three);
      await openTarget(tester, 'b.example.com');
      await tester.tap(find.text('直连').last);
      await settle(tester);
      expect(merges, 0);
    }, variant: windows);

    testWidgets('代理组在同一个菜单里；指定的组订阅里没有了，写明原因', (tester) async {
      await pump(
        tester,
        groups: ['节点选择', '流媒体'],
        seed: [('domain', 'a.example.com', 'match'), ('domain', 'b.example.com', 'match:不在了')],
      );
      expect(
        find.descendant(of: row('b.example.com'), matching: find.textContaining('订阅里没有「不在了」这个组了')),
        findsOneWidget,
      );
      expect(find.descendant(of: row('a.example.com'), matching: find.textContaining('订阅里没有')), findsNothing);
      await openTarget(tester, 'a.example.com');
      expect(find.text('默认（节点选择）'), findsOneWidget);
      await tester.tap(find.text('流媒体').last);
      await settle(tester);
      final id = profile.state.profileId;
      expect(stored(profileId: id), ['domain=a.example.com>match:流媒体', 'domain=b.example.com>match:不在了']);
      expect(find.descendant(of: row('a.example.com'), matching: find.text('流媒体')), findsOneWidget);

      // 添加时用的是同一个菜单
      await pick(tester, 'rule-target', '流媒体');
      await tester.enterText(input, 'c.example.com');
      await add(tester);
      await settle(tester);
      expect(stored(profileId: id).last, 'domain_suffix=c.example.com>match:流媒体');
    }, variant: windows);

    testWidgets('删除键平时不画，鼠标停在哪一行才出现在哪一行；确认后删掉', (tester) async {
      await pump(tester, seed: three);
      final trash = find.byIcon(CsIcons.delete);
      expect(trash, findsNothing);
      await hover(tester, find.text('b.example.com'));
      expect(trash, findsOneWidget);
      expect(find.descendant(of: row('b.example.com'), matching: trash), findsOneWidget);
      await tester.tap(trash);
      await tester.pumpAndSettle();
      expect(find.text('确认删除这条规则吗？'), findsOneWidget);
      await tester.tap(find.text('删除').last);
      await settle(tester);
      expect(stored(), ['domain_suffix=a.example.com>direct', 'domain_suffix=c.example.com>reject']);
      expect(merges, 1);
    }, variant: windows);

    testWidgets('右键菜单：换去向、复制内容、删除', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('b.example.com'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('复制内容'), findsOneWidget);
      // 点右键先选中这一行：表头和菜单里各有一个「删除」
      expect(find.text('已选 1 条'), findsOneWidget);
      expect(find.text('删除'), findsNWidgets(2));
      await tester.tap(find.text('阻断').last);
      await settle(tester);
      expect(stored()[1], 'domain_suffix=b.example.com>reject');
    }, variant: windows);

    // 字号调大、窗口小时最后一行被下沿切开：滚动条一直在，看得出下面还有
    testWidgets('规则放不下：滚动条一直看得到，不只在滚动、悬停时（Mac 上照系统的设置）', (tester) async {
      await pump(tester, seed: three, size: const Size(640, 520), textScale: 1.5);
      final list = find.byWidgetPredicate((w) => w is CustomScrollView && '${w.key}'.contains('rules-'));
      final scrollable = find.descendant(of: list, matching: find.byType(Scrollable)).first;
      expect(tester.state<ScrollableState>(scrollable).position.maxScrollExtent, greaterThan(0), reason: '这个窗口里应放不下');
      double thumb() {
        final bar = find.descendant(of: list, matching: find.byType(Scrollbar));
        final paint = find.descendant(
          of: bar.first,
          matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter),
        );
        return (tester.widget<CustomPaint>(paint.first).foregroundPainter! as ScrollbarPainter).fadeoutOpacityAnimation.value;
      }

      // 停着不动、不悬停：Windows 上滚动条也画着；Mac 上照系统的设置，默认只在滚动时出现
      await tester.pump(const Duration(seconds: 3));
      expect(thumb(), defaultTargetPlatform == TargetPlatform.macOS ? 0 : 1);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

    // Mac 上滚动条平时不出现，要有别的样子看得出下面还有
    testWidgets('规则放不下，macOS：下沿渐隐；Windows 有滚动条，不渐隐', (tester) async {
      await pump(tester, seed: three, size: const Size(640, 520), textScale: 1.5);
      final list = find.byWidgetPredicate((w) => w is CustomScrollView && '${w.key}'.contains('rules-'));
      expect(
        find.ancestor(of: list, matching: find.byType(ShaderMask)),
        defaultTargetPlatform == TargetPlatform.macOS ? findsOneWidget : findsNothing,
      );
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

    testWidgets('读屏：右键菜单的几项挂在每一行自己身上', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, seed: three);
      for (final value in ['a.example.com', 'b.example.com']) {
        expectMenuActionOnRow(tester, row(value), '复制内容');
      }
      handle.dispose();
    }, variant: windows);

    testWidgets('右键菜单分三段：去向、复制内容、删除；字从同一条线开始，每项是鼠标的高度', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('b.example.com'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final menu = find.byType(PopupMenuItem<int>);
      double x(String label) => tester.getTopLeft(find.descendant(of: menu, matching: find.text(label))).dx;
      expect(x('复制内容'), x('直连'));
      expect(x('删除'), x('直连'));
      expect(find.byType(PopupMenuDivider), findsNWidgets(2));
      expect(tester.getSize(menu.last).height, 34);
    }, variant: windows);

    testWidgets('对话框里的宽度放得下匹配方式的全名', (tester) async {
      await pump(tester, seed: [('ip_cidr', '10.0.0.0/8', 'direct')], size: const Size(520, 640));
      // 测试字体一个字一样宽，看不出截没截断：实际的字体里全名宽 105
      expect(tester.getSize(find.text('IP 地址 / CIDR 网段')).width, greaterThanOrEqualTo(110));
    }, variant: windows);

    testWidgets('表格窄得放不下三列（窗口最小，或字号放大）：匹配方式写在内容下面，内容多出一截', (tester) async {
      for (final (size, scale) in const [(Size(448, 568), 1.0), (Size(640, 668), 1.5)]) {
        await pump(tester, seed: three, size: size, textScale: scale);
        final value = tester.getRect(find.text('a.example.com'));
        final type = tester.getRect(find.descendant(of: row('a.example.com'), matching: find.text('域名后缀')));
        expect(type.left, value.left, reason: '$size × $scale');
        expect(type.top, greaterThanOrEqualTo(value.bottom), reason: '$size × $scale');
        expect(find.descendant(of: key('rules-header'), matching: find.text('匹配方式')), findsNothing);
        expect(tester.takeException(), isNull, reason: '$size × $scale');
        await tester.pumpWidget(const SizedBox());
        await sl.reset();
      }
    }, variant: windows);

    testWidgets('窄表格里订阅自带的规则也是同样的排法', (tester) async {
      await pump(
        tester,
        size: const Size(448, 568),
        groups: ['节点选择'],
        builtIn: [
          {
            'domain_suffix': ['x.example.com'],
            'outbound': 'direct',
          },
        ],
      );
      await tester.tap(key('original-rules'));
      await tester.pumpAndSettle();
      final value = tester.getRect(find.text('x.example.com'));
      final type = tester.getRect(find.text('域名后缀'));
      expect(type.left, value.left);
      expect(type.top, greaterThanOrEqualTo(value.bottom));
    }, variant: windows);

    // 先匹配的先生效：新加的一条排在本层最后，表格里也画在最后，和下次进这一页时一样
    testWidgets('加了一条：画在它生效的位置（本层最后），和重新进这一页时一样；表格滚到它', (tester) async {
      final many = [for (var i = 0; i < 30; i++) ('domain_suffix', 'site$i.example.com', 'direct')];
      await pump(tester, seed: many);
      await tester.enterText(input, 'new.example.com');
      await add(tester);
      await settle(tester);

      final viewport = tester.getRect(find.byType(CustomScrollView));
      final added = tester.getRect(row('new.example.com'));
      expect(added.top, greaterThanOrEqualTo(viewport.top));
      expect(added.bottom, lessThanOrEqualTo(viewport.bottom));
      // 紧挨在原来最后一条的下面
      expect(tester.getRect(row('site29.example.com')).bottom, lessThanOrEqualTo(added.top + 1));

      final shown = [for (final e in BlocProvider.of<AppendRulesCubit>(tester.element(input)).state.entries) e.value];
      // 重新进这一页时按库里的先后列出来
      expect(shown, [for (final r in rules.globalRules()) r.value]);
      expect(shown.last, 'new.example.com');
    }, variant: windows);

    testWidgets('加了一条：这一行用选中的底色亮一下，约 1 秒后褪掉；不算选中', (tester) async {
      await pump(tester, seed: three);
      await tester.enterText(input, 'new.example.com');
      await add(tester);
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump();
      }
      Color? flash() => (tester
                  .widget<AnimatedContainer>(find.descendant(of: row('new.example.com'), matching: key('rule-row-flash')))
                  .decoration as BoxDecoration?)
              ?.color;
      final tone = AppTone.of(tester.element(input));
      expect(flash(), DesktopLook.selectedFill(tone));
      expect(key('rules-selection'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(flash()?.a, 0);
    }, variant: windows);

    testWidgets('减少动态效果开着：亮一下不带渐变', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pump(tester, seed: three);
      await tester.enterText(input, 'new.example.com');
      await add(tester);
      await settle(tester);
      final flash = find.descendant(of: row('new.example.com'), matching: key('rule-row-flash'));
      expect(tester.widget<AnimatedContainer>(flash).duration, Duration.zero);
    }, variant: windows);

    testWidgets('还没有规则：写一句话；加了一条就不写了', (tester) async {
      await pump(tester);
      expect(key('rules-empty'), findsOneWidget);
      await tester.enterText(input, 'example.com');
      await add(tester);
      await settle(tester);
      expect(key('rules-empty'), findsNothing);
    }, variant: windows);

    // 加好以后新行只是亮一下：读屏要听到一句确认
    for (final (locale, said) in const [
      (Locale('zh'), '已添加 example.com'),
      (Locale('en'), 'Added example.com'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '已新增 example.com'),
    ]) {
      testWidgets('按 Enter 加好一条：读屏播一句「已添加」和内容（$locale）', (tester) async {
        final announced = <String>[];
        tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
          message,
        ) async {
          final m = message as Map<dynamic, dynamic>;
          if (m['type'] == 'announce') announced.add((m['data'] as Map<dynamic, dynamic>)['message'] as String);
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
        );
        await pump(tester, locale: locale);
        await tester.enterText(input, 'example.com');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        expect(stored(), hasLength(1));
        expect(announced, contains(said));
      }, variant: windows);
    }

    // 先后说明页头已经写着：空状态说规则能做什么，不再写一遍先后
    for (final (locale, text) in const [
      (Locale('zh'), '还没有规则。规则可以让指定的网站或程序直连、走代理或阻断。'),
      (Locale('en'), 'No rules yet. A rule can send a website or app direct, through the proxy, or block it.'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '還沒有規則。規則可以讓指定的網站或程式直連、走代理或阻擋。'),
    ]) {
      testWidgets('还没有规则的那句话不重复页头的先后说明（$locale）', (tester) async {
        await pump(tester, locale: locale);
        expect(find.descendant(of: key('rules-empty'), matching: find.text(text)), findsOneWidget);
      }, variant: windows);
    }

    // macOS 不能按程序匹配（见 RuleRegistry.selectable）：空状态也不提程序
    for (final (locale, text) in const [
      (Locale('zh'), '还没有规则。规则可以让指定的网站直连、走代理或阻断。'),
      (Locale('en'), 'No rules yet. A rule can send a website direct, through the proxy, or block it.'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '還沒有規則。規則可以讓指定的網站直連、走代理或阻擋。'),
    ]) {
      testWidgets('macOS：还没有规则的那句话不提程序（$locale）', (tester) async {
        await pump(tester, locale: locale);
        expect(find.descendant(of: key('rules-empty'), matching: find.text(text)), findsOneWidget);
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
    }

    testWidgets('读屏：一行读内容、匹配方式和去向，报选没选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, seed: three);
      expect(find.bySemanticsLabel(RegExp('a.example.com.*域名后缀.*去向 直连')), findsOneWidget);
      handle.dispose();
    }, variant: windows);
  });

  group('尺寸表', () {
    const size = Size(624, 668);
    final body = find.descendant(of: key('rule-value'), matching: find.byType(EditableText));

    testWidgets('范围切换 32，输入框、下拉框和「添加」36，表头 33，一行 42；框从 14 起，字从 24 起', (tester) async {
      await pump(tester, seed: three, groups: ['节点选择'], size: size, textScale: kDesktopTextScale);
      expect(tester.getSize(find.byType(SegmentCell).first).height, 32);
      expect(tester.getTopLeft(find.byType(SegmentCell).first).dx, 14);
      for (final k in ['rule-type', 'rule-target', 'rule-confirm']) {
        expect(tester.getSize(key(k)).height, 36, reason: k);
      }
      final field = find.ancestor(of: key('rule-value'), matching: find.byType(FieldFrame));
      expect(tester.getSize(field).height, 36);
      expect(tester.getSize(find.byType(RuleTableHeader)).height, 33);
      expect(tester.getSize(find.byType(RuleTableRow).first).height, 42);

      expect(tester.getTopLeft(field).dx, 14);
      expect(tester.getTopLeft(key('rule-type')).dx, 14);
      expect(tester.getTopRight(key('rule-confirm')).dx, size.width - 14);
      expect(tester.getTopLeft(find.byType(PageTitle)).dx, lessThanOrEqualTo(14));
      expect(tester.getTopLeft(body).dx, 24);
      Finder said(Finder of) => find.descendant(of: of, matching: find.byType(Text)).first;
      expect(tester.getTopLeft(said(key('rule-type'))).dx, 24);
      expect(tester.getTopLeft(said(key('rule-hint'))).dx, 24);
      expect(tester.getTopLeft(said(find.byType(RuleTableHeader))).dx, 24);
      expect(tester.getTopLeft(said(find.byType(RuleTableRow).first)).dx, 24);
    }, variant: both);

    testWidgets('占位、填好的字、下拉框里的字：字号、字重、字距一样，只有颜色不同', (tester) async {
      await pump(tester, size: size, textScale: kDesktopTextScale);
      final tone = AppTone.of(tester.element(input));
      (double?, FontWeight?, double?) shape(TextStyle s) => (s.fontSize, s.fontWeight, s.letterSpacing);
      final field = tester.widget<TextField>(input);
      final drop = tester
          .widget<Text>(find.descendant(of: key('rule-type'), matching: find.byType(Text)).first)
          .style!;
      final hint = tester.widget<Text>(find.descendant(of: find.byType(FieldHint), matching: find.byType(Text)).first).style!;
      expect(shape(field.style!), shape(hint));
      expect(shape(field.style!), shape(drop));
      expect(field.style!.letterSpacing, 0);
      expect(field.style!.color, tone.ink);
      expect(hint.color, tone.mut);
    }, variant: both);

    testWidgets('「添加」在内容、匹配方式、去向后面：窄窗口在第二行的末尾，宽窗口在这一行的末尾；Tab 也按这个先后', (tester) async {
      for (final width in [448.0, 624.0, 1000.0]) {
        await pump(tester, size: Size(width, 668), textScale: kDesktopTextScale);
        double y(String k) => tester.getCenter(key(k)).dy;
        double x(String k) => tester.getCenter(key(k)).dx;
        expect(y('rule-confirm'), y('rule-target'), reason: '$width');
        expect(y('rule-type'), y('rule-target'), reason: '$width');
        expect([x('rule-type'), x('rule-target'), x('rule-confirm')], orderedEquals([
          x('rule-type'),
          x('rule-target'),
          x('rule-confirm'),
        ]..sort()), reason: '$width');
        await tester.tap(input);
        await tester.enterText(input, 'example.com');
        await tester.pumpAndSettle();
        bool on(String k) {
          final at = FocusManager.instance.primaryFocus?.context;
          final want = tester.element(key(k));
          var hit = at == want;
          at?.visitAncestorElements((e) {
            hit = hit || e == want;
            return !hit;
          });
          return hit;
        }

        final seen = <String>[];
        for (var i = 0; i < 6 && !seen.contains('rule-confirm'); i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          for (final k in ['rule-type', 'rule-target', 'rule-confirm']) {
            if (on(k)) seen.add(k);
          }
        }
        expect(seen, ['rule-type', 'rule-target', 'rule-confirm'], reason: '$width');
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async => sl.reset());
      }
    }, variant: windows);

    testWidgets('没内容时「添加」不能点，样子也和次要按钮分得开', (tester) async {
      await pump(tester, size: size, textScale: kDesktopTextScale);
      final tone = AppTone.of(tester.element(input));
      (Color, Color) look() {
        final box = tester
            .widgetList<DecoratedBox>(find.descendant(of: key('rule-confirm'), matching: find.byType(DecoratedBox)))
            .map((b) => b.decoration)
            .whereType<ShapeDecoration>()
            .single;
        final label = tester.widget<Text>(find.descendant(of: key('rule-confirm'), matching: find.byType(Text)));
        return (box.color!, label.style!.color!);
      }

      expect(look(), (DesktopLook.disabledFill(tone), tone.mut));
      expect(DesktopLook.disabledFill(tone), isNot(DesktopLook.fill(tone)));
      await add(tester);
      await tester.pumpAndSettle();
      expect(tester.widget<FieldFrame>(find.ancestor(of: input, matching: find.byType(FieldFrame))).error, isFalse);
      // 有内容、但眼下更要紧的是「重新连接」：是次要按钮
      await tester.enterText(input, 'example.com');
      RuleApplier.of(profile, null).pending.value = true;
      await tester.pumpAndSettle();
      expect(look(), (DesktopLook.fill(tone), tone.ink));
    }, variant: both);
  });

  group('选中', () {
    testWidgets('点一行选中它，再点别的换过去；按 Ctrl 加减，按 Shift 连选；表头写选了几条', (tester) async {
      await pump(tester, seed: three);
      expect(key('rules-select'), findsNothing);
      final top = tester.getTopLeft(row('a.example.com')).dy;
      await tester.tap(find.text('a.example.com'));
      await tester.pumpAndSettle();
      expect(find.text('已选 1 条'), findsOneWidget);
      // 表头换成选中的条数，表格不动
      expect(tester.getTopLeft(row('a.example.com')).dy, top);
      await tester.tap(find.text('b.example.com'));
      await tester.pumpAndSettle();
      expect(find.text('已选 1 条'), findsOneWidget);
      await clickWith(tester, LogicalKeyboardKey.controlLeft, find.text('c.example.com'));
      expect(find.text('已选 2 条'), findsOneWidget);
      await clickWith(tester, LogicalKeyboardKey.controlLeft, find.text('c.example.com'));
      expect(find.text('已选 1 条'), findsOneWidget);
      await tester.tap(find.text('a.example.com'));
      await clickWith(tester, LogicalKeyboardKey.shiftLeft, find.text('c.example.com'));
      expect(find.text('已选 3 条'), findsOneWidget);
    }, variant: windows);

    testWidgets('macOS 上是 Command', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('a.example.com'));
      await clickWith(tester, LogicalKeyboardKey.metaLeft, find.text('c.example.com'));
      expect(find.text('已选 2 条'), findsOneWidget);
    }, variant: macOS);

    testWidgets('按 Delete 一次删掉选中的：确认一次，生效一次，没选的留着', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('a.example.com'));
      await clickWith(tester, LogicalKeyboardKey.controlLeft, find.text('c.example.com'));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('确认删除这 2 条规则吗？'), findsOneWidget);
      await tester.tap(find.text('删除').last);
      await settle(tester);
      expect(stored(), ['domain_suffix=b.example.com>direct']);
      expect(merges, 1);
      expect(key('rules-selection'), findsNothing);
    }, variant: windows);

    testWidgets('在选中的几条上点右键：菜单是对这几条的删除，不给只对一条的去向', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('a.example.com'));
      await clickWith(tester, LogicalKeyboardKey.shiftLeft, find.text('b.example.com'));
      await tester.tap(find.text('b.example.com'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('复制内容'), findsNothing);
      await tester.tap(find.text('删除').last);
      await tester.pumpAndSettle();
      expect(find.text('确认删除这 2 条规则吗？'), findsOneWidget);
    }, variant: windows);

    testWidgets('Esc、点空白处、点「取消选择」都取消选中；Ctrl+A 全选', (tester) async {
      await pump(tester, seed: three);
      Future<void> select() async {
        await tester.tap(find.text('a.example.com'));
        await tester.pumpAndSettle();
        expect(key('rules-selection'), findsOneWidget);
      }

      await select();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(key('rules-selection'), findsNothing);
      await select();
      await tester.tapAt(const Offset(300, 600));
      await tester.pumpAndSettle();
      expect(key('rules-selection'), findsNothing);
      await select();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('已选 3 条'), findsOneWidget);
      await tester.tap(key('rules-deselect'));
      await tester.pumpAndSettle();
      expect(key('rules-selection'), findsNothing);
    }, variant: windows);

    testWidgets('选中一行以后把它滚出去：Delete、上下键、全选、Esc 照样有效', (tester) async {
      await pump(tester, seed: [for (var i = 100; i < 300; i++) ('domain_suffix', 'r$i.example.com', 'direct')]);
      final list = tester
          .state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)))
          .position;
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('r103.example.com'));
      await tester.pumpAndSettle();
      list.jumpTo(4000);
      await tester.pumpAndSettle();
      expect(find.text('已选 1 条'), findsOneWidget);
      // 取消以后再按一次还有效：确认框关掉，焦点回到表格
      for (var i = 0; i < 2; i++) {
        await press(LogicalKeyboardKey.delete);
        expect(find.text('确认删除'), findsOneWidget, reason: '第 ${i + 1} 次');
        await press(LogicalKeyboardKey.escape);
        expect(find.text('确认删除'), findsNothing);
        expect(list.pixels, 4000);
      }
      // 向下：选中下一条，滚回来看得见
      await press(LogicalKeyboardKey.arrowDown);
      final next = tester.getRect(row('r104.example.com'));
      expect(tester.getRect(find.byType(CustomScrollView)).expandToInclude(next), tester.getRect(find.byType(CustomScrollView)));
      list.jumpTo(4000);
      await tester.pumpAndSettle();
      await press(LogicalKeyboardKey.delete);
      await tester.tap(find.text('删除').last);
      await settle(tester);
      expect(stored(), isNot(contains('domain_suffix=r104.example.com>direct')));
      expect(stored(), hasLength(199));

      list.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('r103.example.com'));
      await tester.pumpAndSettle();
      list.jumpTo(4000);
      await tester.pumpAndSettle();
      final held = defaultTargetPlatform == TargetPlatform.macOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(held);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(held);
      await tester.pumpAndSettle();
      expect(find.text('已选 199 条'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(key('rules-selection'), findsNothing);
      expect(list.pixels, 4000);
    }, variant: both);

    testWidgets('只用键盘：Tab 到一行，Delete 删的是这一行；一行只停一次', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(input);
      await tester.pumpAndSettle();
      bool onRow(String value) {
        final focus = FocusManager.instance.primaryFocus!.context!;
        return find.descendant(of: row(value), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
      }

      for (var i = 0; i < 12 && !onRow('a.example.com'); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(onRow('a.example.com'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(onRow('b.example.com'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').last);
      await settle(tester);
      expect(stored(), ['domain_suffix=a.example.com>direct', 'domain_suffix=c.example.com>reject']);
    }, variant: windows);

    testWidgets('没有选中时 Tab 到一行再按 Shift+↓：从这一行连选到下一行', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(input);
      await tester.pumpAndSettle();
      bool onRow(String value) {
        final focus = FocusManager.instance.primaryFocus!.context!;
        return find.descendant(of: row(value), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
      }

      for (var i = 0; i < 12 && !onRow('a.example.com'); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(onRow('a.example.com'), isTrue);
      expect(key('rules-selection'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(find.text('已选 2 条'), findsOneWidget, reason: 'Shift+↓ 应从焦点所在的第一行连选到第二行');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('已选 3 条'), findsOneWidget);
    }, variant: windows);

    const longValue = 'a-very-long-subdomain-name-that-does-not-fit-in-the-column.example.com';
    bool cut(WidgetTester tester) => tester
        .renderObject<RenderParagraph>(find.descendant(of: row(longValue), matching: find.text(longValue)))
        .didExceedMaxLines;

    testWidgets('只用键盘：Tab 到一行，内容写不全时出现全文；焦点移走就收起', (tester) async {
      await pump(tester, seed: [('domain_suffix', longValue, 'direct'), ...three]);
      expect(cut(tester), isTrue);
      await tester.tap(input);
      await tester.pumpAndSettle();
      bool onRow(String value) {
        final focus = FocusManager.instance.primaryFocus!.context!;
        return find.descendant(of: row(value), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
      }

      for (var i = 0; i < 12 && !onRow(longValue); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(onRow(longValue), isTrue);
      // 一份在行里，一份在提示里
      expect(find.text(longValue), findsNWidgets(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(onRow('a.example.com'), isTrue);
      expect(find.text(longValue), findsOneWidget);
    }, variant: windows);

    testWidgets('用鼠标点一行（焦点也落到这一行）：鼠标移开后不留着全文', (tester) async {
      await pump(tester, seed: [('domain_suffix', longValue, 'direct'), ...three]);
      expect(cut(tester), isTrue);
      final name = find.descendant(of: row(longValue), matching: find.text(longValue));
      final mouse = await hover(tester, name);
      await mouse.down(tester.getCenter(name));
      await mouse.up();
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus!.context!;
      expect(find.descendant(of: row(longValue), matching: find.byWidget(focus.widget)).evaluate(), contains(focus));
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text(longValue), findsOneWidget);
    }, variant: windows);
  });

  testWidgets('有改动等着重新连接：提示和按钮在标题那一行，出现时下面的内容不动', (tester) async {
    await pump(tester, seed: three);
    final top = tester.getTopLeft(input).dy;
    final title = tester.getCenter(find.text('规则')).dy;
    RuleApplier.of(profile, null).pending.value = true;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(input).dy, top);
    expect(tester.getCenter(key('rules-reconnect')).dy, closeTo(title, 2));
    expect(find.text('有改动，重新连接后生效'), findsOneWidget);
    await tester.tap(key('rules-reconnect'));
    await settle(tester);
    expect(merges, 1);
  }, variant: windows);

  for (final width in const [1320.0, 460.0]) {
    testWidgets('顶上几层（标题、范围、输入行和说明、表头）之间同一个间距，至少 12（宽 $width）', (tester) async {
      await pump(tester, seed: three, groups: ['节点选择'], size: Size(width, 784));
      final title = tester.getRect(find.byType(PageTitle));
      final scope = tester.getRect(key('rule-scope-block'));
      final tools = tester.getRect(find.byType(RuleToolRow));
      final hint = tester.getRect(key('rule-hint'));
      final header = tester.getRect(find.byType(RuleTableHeader));
      final gaps = [scope.top - title.bottom, tools.top - scope.bottom, header.top - hint.bottom];
      expect(gaps.toSet(), hasLength(1), reason: '$gaps');
      expect(gaps.first, greaterThanOrEqualTo(12));
      // 说明跟着输入行，比层与层之间近
      expect(hint.bottom, tools.bottom);
    }, variant: windows);
  }

  testWidgets('从订阅进来的那一页没有范围切换：标题和输入行之间也是同一个间距', (tester) async {
    await pump(tester, seed: three, groups: ['节点选择'], inShell: false, size: const Size(1320, 784));
    expect(key('rule-scope'), findsNothing);
    final gap = tester.getRect(find.byType(RuleToolRow)).top - tester.getRect(find.byType(PageTitle)).bottom;
    expect(gap, DesktopLook.layerGap);
  }, variant: windows);

  testWidgets('表格铺满窗口，左右各留 14；多出来的宽几列按比例分，规则内容分得最多；滚动条在窗口边上', (tester) async {
    await pump(tester, seed: three, size: const Size(1000, 784));
    double left(String header) =>
        tester.getRect(find.descendant(of: key('rules-header'), matching: find.text(header))).left;
    final before = (type: left('匹配方式'), target: left('去向'));
    var last = 1000.0;
    for (final width in [1320.0, 1536.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 784);
      await tester.pumpAndSettle();
      final table = tester.getRect(row('a.example.com'));
      expect((table.left, table.right), (14.0, width - 14), reason: '$width');
      expect(tester.getRect(key('rule-confirm')).right, width - 14, reason: '$width');
      expect(tester.getSize(find.byType(CustomScrollView)).width, width, reason: '$width');
      // 每一行的去向仍对着表头
      final target = find.descendant(of: row('a.example.com'), matching: key('rule-row-target'));
      expect(tester.getRect(target).left + RuleColumns.targetInset, closeTo(left('去向'), 0.5), reason: '$width');
      last = width;
    }
    final extra = last - 1000;
    final content = left('匹配方式') - before.type;
    final type = left('去向') - before.target - content;
    expect(type, greaterThan(0));
    expect(extra - content - type, greaterThan(0), reason: '去向那一列也变宽');
    expect(content, greaterThan(extra / 2));
  }, variant: windows);

  testWidgets('订阅自带的规则：平时一行，点开是同样的三列，只能看', (tester) async {
    await pump(
      tester,
      groups: ['节点选择'],
      builtIn: [
        {
          'domain_suffix': ['x.example.com', 'y.example.com', 'z.example.com'],
          'outbound': '节点选择',
        },
        {'ip_is_private': true, 'outbound': 'direct'},
      ],
    );
    expect(find.text('订阅自带的规则 · 2 条'), findsOneWidget);
    expect(find.textContaining('x.example.com'), findsNothing);
    await tester.tap(key('original-rules'));
    await tester.pumpAndSettle();
    expect(find.text('x.example.com, y.example.com 等 3 个'), findsOneWidget);
    expect(find.text('局域网地址'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('节点选择')).dx,
      tester.getTopLeft(find.descendant(of: key('rules-header'), matching: find.text('去向'))).dx,
    );
    // 点一行看全部的值
    await tester.tap(find.text('x.example.com, y.example.com 等 3 个'));
    await tester.pumpAndSettle();
    expect(find.textContaining('z.example.com'), findsOneWidget);
    expect(key('rules-selection'), findsNothing);
  }, variant: windows);

  testWidgets('订阅自带的规则：点开看全部值的那一条，滚远再回来还是开着', (tester) async {
    await pump(
      tester,
      groups: ['节点选择'],
      builtIn: [
        for (var i = 100; i < 300; i++)
          {
            'domain_suffix': [for (final part in ['x', 'y', 'z']) '$part$i.example.com'],
            'outbound': '节点选择',
          },
      ],
    );
    await tester.tap(key('original-rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('x102.example.com, y102.example.com 等 3 个'));
    await tester.pumpAndSettle();
    expect(find.textContaining('z102.example.com'), findsOneWidget);
    final list = tester
        .state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)))
        .position;
    list.jumpTo(3000);
    await tester.pumpAndSettle();
    list.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.textContaining('z102.example.com'), findsOneWidget);
    expect(find.textContaining('z103.example.com'), findsNothing);
    // 整组收起再点开：每一条都是合着的
    for (var i = 0; i < 2; i++) {
      await tester.tap(key('original-rules'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('z102.example.com'), findsNothing);
  }, variant: windows);

  testWidgets('触控的平台不变：仍是原来的添加入口', (tester) async {
    await pump(tester);
    expect(key('add-rule'), findsOneWidget);
    expect(key('rules-header'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

class _Profile extends ProfileCubit {
  _Profile({required super.vpnBloc, required super.initialProfileId});

  @override
  Future<void> select(int profileId) async {}
}

class _Settings extends GlobalSettingsCubit {
  _Settings()
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        defaultUserAgentLoader: () async => '',
      );

  void use(ProxyMode mode) => emit(state.copyWith(proxyMode: mode));
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.path);

  @override
  final String path;

  @override
  String get name => path.split(r'\').last;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 系统的文件选择框：选中 [path]，为 null 是取消。
class _FakePicker extends FilePickerPlatform {
  String? path;
  List<String>? extensions;
  bool? locksWindow;
  String? title;
  int opened = 0;

  /// 给了就等它完成才返回：选择框还开着。
  Completer<void>? showing;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    extensions = allowedExtensions;
    title = dialogTitle;
    locksWindow = windowsOptions.lockParentWindow;
    opened++;
    await showing?.future;
    final picked = path;
    return picked == null ? null : _PickedFile(picked);
  }
}
