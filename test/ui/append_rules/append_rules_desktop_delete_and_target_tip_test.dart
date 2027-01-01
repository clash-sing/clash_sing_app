import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/rule_applier.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_table.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 鼠标操作的平台上的规则页：取消选择以后 Delete 不删看不见焦点框的行；被截断的去向鼠标停着看得到全文。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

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


  Finder key(String k) => find.byKey(ValueKey(k));
  final input = key('rule-value');
  Finder row(String value) => find.ancestor(
    of: find.text(value),
    matching: find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('user-rule-');
    }),
  );

  Future<TestGesture> hover(WidgetTester tester, Finder at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(at));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return mouse;
  }

  const three = [
    ('domain_suffix', 'a.example.com', 'direct'),
    ('domain_suffix', 'b.example.com', 'direct'),
    ('domain_suffix', 'c.example.com', 'reject'),
  ];
  final confirm = find.textContaining('确认删除');

  group('取消选择以后按删除键', () {
    Future<void> pickThenClear(WidgetTester tester, Future<void> Function() clear) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('b.example.com'));
      await tester.pumpAndSettle();
      expect(key('rules-selection'), findsOneWidget, reason: '点一行应当选中它（测试的前提）');
      await clear();
      await tester.pumpAndSettle();
      expect(key('rules-selection'), findsNothing, reason: '应当已取消选择（测试的前提）');
    }

    testWidgets('鼠标点一行、点空白取消选择，再按 Delete：不弹删除确认', (tester) async {
      await pickThenClear(tester, () => tester.tapAt(const Offset(300, 600)));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing, reason: '没有选中行、焦点框也看不见时 Delete 不应当弹删除确认');
    }, variant: windows);

    testWidgets('鼠标点一行、按 Esc 取消选择，再按 Delete：不弹删除确认', (tester) async {
      await pickThenClear(tester, () => tester.sendKeyEvent(LogicalKeyboardKey.escape));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing, reason: '没有选中行、焦点框也看不见时 Delete 不应当弹删除确认');
    }, variant: windows);

    testWidgets('鼠标点一行、点「取消选择」，再按 Delete：不弹删除确认', (tester) async {
      await pickThenClear(tester, () => tester.tap(key('rules-deselect')));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing, reason: '没有选中行、焦点框也看不见时 Delete 不应当弹删除确认');
    }, variant: windows);

    testWidgets('macOS：鼠标点一行、点空白取消选择，再按退格：不弹删除确认', (tester) async {
      await pickThenClear(tester, () => tester.tapAt(const Offset(300, 600)));
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing, reason: '没有选中行、焦点框也看不见时退格不应当弹删除确认');
    }, variant: macOS);

    testWidgets('选中着按 Delete：删选中的', (tester) async {
      await pump(tester, seed: three);
      await tester.tap(find.text('b.example.com'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('确认删除这条规则吗？'), findsOneWidget);
    }, variant: windows);

    testWidgets('用键盘 Tab 进表（焦点框看得见、没选中）按 Delete：仍删焦点那一行', (tester) async {
      await pump(tester, seed: three);
      // 先用鼠标点一行再取消：之后改用键盘时焦点框重新画出来
      await tester.tap(find.text('b.example.com'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(300, 600));
      await tester.pumpAndSettle();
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
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('确认删除这条规则吗？'), findsOneWidget);
    }, variant: windows);
  });

  group('用键盘删掉一行以后，焦点还在表里', () {
    final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

    bool onRow(String value) {
      final focus = FocusManager.instance.primaryFocus?.context;
      return focus != null &&
          find.descendant(of: row(value), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
    }

    /// 等写库做完。
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pumpAndSettle();
      }
    }

    /// 从输入框按 ↓ 进表，走到第 [index] 行。
    Future<void> walkTo(WidgetTester tester, int index) async {
      await tester.tap(input);
      await tester.pumpAndSettle();
      for (var i = 0; i <= index; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
    }

    Future<void> deleteAndConfirm(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(confirm, findsWidgets);
      await tester.tap(find.text('删除').last);
      await settle(tester);
    }

    testWidgets('到同一个位置的那一行，接着按 Delete 删的是它', (tester) async {
      await pump(tester, seed: three);
      await walkTo(tester, 1);
      expect(onRow('b.example.com'), isTrue, reason: '测试的前提');
      await deleteAndConfirm(tester);
      expect(find.text('b.example.com'), findsNothing);
      expect(onRow('c.example.com'), isTrue);
      await deleteAndConfirm(tester);
      expect(find.text('c.example.com'), findsNothing);
      // 删的是最后一行：到上一行
      expect(onRow('a.example.com'), isTrue);
    }, variant: desktop);

    testWidgets('连着选几行一起删：到删掉的那一段后面的一行', (tester) async {
      await pump(tester, seed: [...three, ('domain_suffix', 'd.example.com', 'direct')]);
      await walkTo(tester, 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await deleteAndConfirm(tester);
      expect(find.text('b.example.com'), findsNothing);
      expect(find.text('c.example.com'), findsNothing);
      expect(onRow('d.example.com'), isTrue);
    }, variant: desktop);

    testWidgets('焦点不在表里时，用鼠标点行尾的删除不会把焦点拉进表里', (tester) async {
      await pump(tester, seed: three);
      final mouse = await hover(tester, find.text('b.example.com'));
      await mouse.removePointer();
      await tester.tap(find.descendant(of: row('b.example.com'), matching: find.byIcon(CsIcons.delete)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').last);
      await settle(tester);
      expect(find.text('b.example.com'), findsNothing);
      expect(onRow('a.example.com') || onRow('c.example.com'), isFalse);
    }, variant: desktop);

    for (final menu in [false, true]) {
      testWidgets('点过一行再用鼠标删掉它（${menu ? '右键菜单' : '行尾的删除'}）：不冒出焦点框，按 ↑ 从原来的位置接着走', (tester) async {
        await pump(tester, seed: three);
        await tester.tap(find.text('b.example.com'));
        await tester.pumpAndSettle();
        if (menu) {
          await tester.tap(find.text('b.example.com'), buttons: kSecondaryButton);
          await tester.pumpAndSettle();
          await tester.tap(find.text('删除').last);
        } else {
          await hover(tester, find.text('b.example.com'));
          await tester.tap(find.descendant(of: row('b.example.com'), matching: find.byIcon(CsIcons.delete)));
        }
        await tester.pumpAndSettle();
        expect(confirm, findsWidgets);
        await tester.tap(find.text('删除').last);
        await settle(tester);
        expect(find.text('b.example.com'), findsNothing);
        expect(tester.widget<RuleTableRow>(row('c.example.com')).showFocus, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(onRow('a.example.com'), isTrue);
        expect(tester.widget<RuleTableRow>(row('a.example.com')).showFocus, isTrue);
      }, variant: desktop);
    }
  });

  group('被截断的去向', () {
    const longGroup = 'Streaming Services - United States Example';

    Finder tipWith(String message) => find.byWidgetPredicate((w) => w is Tooltip && w.message == message);

    testWidgets('订阅自带的规则：去向写不全时鼠标停着出现全文', (tester) async {
      await pump(
        tester,
        groups: ['节点选择', longGroup],
        builtIn: [
          {
            'domain_suffix': ['x.example.com'],
            'outbound': longGroup,
          },
        ],
      );
      await tester.tap(key('original-rules'));
      await tester.pumpAndSettle();
      final target = find.descendant(of: find.byType(OriginalRuleTableRow), matching: find.text(longGroup));
      expect(tester.renderObject<RenderParagraph>(target).didExceedMaxLines, isTrue, reason: '去向应当写不全（测试的前提）');
      final before = find.text(longGroup).evaluate().length;
      await hover(tester, target);
      expect(tipWith(longGroup), findsOneWidget, reason: '被截断的去向鼠标停着时应当有全文提示');
      expect(find.text(longGroup).evaluate().length, before + 1, reason: '提示里应当画出去向的全文');
    }, variant: windows);

    testWidgets('附加的规则：去向写不全时鼠标停着出现全文', (tester) async {
      await pump(tester, groups: ['节点选择', longGroup], seed: [('domain_suffix', 'a.example.com', 'match:$longGroup')]);
      final target = find.descendant(of: row('a.example.com'), matching: find.text(longGroup));
      expect(tester.renderObject<RenderParagraph>(target).didExceedMaxLines, isTrue, reason: '去向应当写不全（测试的前提）');
      final before = find.text(longGroup).evaluate().length;
      await hover(tester, target);
      expect(tipWith(longGroup), findsOneWidget, reason: '被截断的去向鼠标停着时应当有全文提示');
      expect(find.text(longGroup).evaluate().length, before + 1, reason: '提示里应当画出去向的全文');
    }, variant: windows);

    testWidgets('去向写得下：不出提示', (tester) async {
      await pump(
        tester,
        groups: ['节点选择'],
        builtIn: [
          {
            'domain_suffix': ['x.example.com'],
            'outbound': '节点选择',
          },
        ],
      );
      await tester.tap(key('original-rules'));
      await tester.pumpAndSettle();
      await hover(tester, find.descendant(of: find.byType(OriginalRuleTableRow), matching: find.text('节点选择')));
      expect(tipWith('节点选择'), findsNothing);
    }, variant: windows);
  });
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

