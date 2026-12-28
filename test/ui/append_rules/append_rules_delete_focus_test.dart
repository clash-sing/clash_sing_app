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
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_table.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 鼠标操作的平台上的规则页：删掉规则以后，焦点落到接替它的那一行，看得见，也知道该不该画焦点框。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  final opened = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    loadedDefaultRules = null;
    RuleApplier.debugMergeOnly = () async {};
  });
  tearDown(() async {
    RuleApplier.debugMergeOnly = null;
    sl.reset();
    for (final db in opened) {
      await db.close();
    }
    opened.clear();
  });

  String value(int i) => 'r$i.example.com';

  /// 打开规则页，里面有 [count] 条规则。
  Future<void> pump(WidgetTester tester, int count) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 668);
    addTearDown(tester.view.reset);
    final items = SubscriptionItemCubit();
    addTearDown(items.close);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('append_rules_delete_focus_test');
      mockPathProviderChannel(tmp.path);
      final db = AppDatabase(NativeDatabase.memory());
      opened.add(db);
      final profiles = ProfileRepository(db: db, pathOf: testProfilePathOf(tmp.path));
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      for (var i = 0; i < count; i++) {
        await rules.add(profileId: null, target: 'direct', ruleType: 'domain_suffix', value: value(i));
      }
    });
    final vpn = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpn.close);
    final profile = _Profile(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    final settings = _Settings();
    addTearDown(settings.close);
    sl.registerSingleton<ProfileCubit>(profile);
    sl.registerSingleton<SubscriptionItemCubit>(items);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<GlobalSettingsCubit>.value(value: settings),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const DesktopShellScope(child: Material(child: AppendRulesPage(inShell: true))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  Finder row(int i) =>
      find.byWidgetPredicate((w) => w is RuleTableRow && w.entry.value == value(i), description: '第 $i 条规则');
  final list = find.byType(CustomScrollView);
  ScrollPosition position(WidgetTester tester) => tester.widget<CustomScrollView>(list).controller!.position;

  bool onRow(int i) {
    final focus = FocusManager.instance.primaryFocus?.context;
    return focus != null &&
        find.descendant(of: row(i), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
  }

  /// 这一行画着键盘的焦点框。
  bool ringed(WidgetTester tester, int i) {
    final sel = AppTone.of(tester.element(row(i))).sel;
    return tester.widgetList<DecoratedBox>(find.descendant(of: row(i), matching: find.byType(DecoratedBox))).any((box) {
      final decoration = box.decoration;
      return box.position == DecorationPosition.foreground &&
          decoration is BoxDecoration &&
          decoration.border is Border &&
          (decoration.border! as Border).top.color == sel;
    });
  }

  /// 等写库做完。
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey k, {bool shift = false}) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(k);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
  }

  Future<void> click(WidgetTester tester, Finder at, {int buttons = kPrimaryButton}) async {
    await tester.tap(at, kind: PointerDeviceKind.mouse, buttons: buttons);
    await tester.pumpAndSettle();
  }

  /// 从输入框按 ↓ 进表，走到第 [index] 行。
  Future<void> walkTo(WidgetTester tester, int index) async {
    await click(tester, key('rule-value'));
    for (var i = 0; i <= index; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(onRow(index), isTrue, reason: '测试的前提');
  }

  /// 焦点停在 [what] 所在的那一项上。
  bool focusedOn(Finder what) {
    final node = FocusManager.instance.primaryFocus!;
    return node is! FocusScopeNode &&
        find.ancestor(of: what, matching: find.byWidget(node.context!.widget)).evaluate().isNotEmpty;
  }

  /// 一直按 [k]，走到「删除」，回车。
  Future<void> chooseDelete(WidgetTester tester, LogicalKeyboardKey k) async {
    final item = find.text('删除').last;
    for (var i = 0; i < 8 && !focusedOn(item); i++) {
      await press(tester, k);
    }
    expect(focusedOn(item), isTrue, reason: '测试的前提');
    await press(tester, LogicalKeyboardKey.enter);
  }

  /// 确认框已经开着：用键盘确认。
  Future<void> confirmByKey(WidgetTester tester) async {
    expect(find.text('确认删除'), findsOneWidget, reason: '测试的前提');
    await chooseDelete(tester, LogicalKeyboardKey.tab);
    await settle(tester);
  }

  Future<void> confirmByMouse(WidgetTester tester) async {
    expect(find.text('确认删除'), findsOneWidget, reason: '测试的前提');
    await tester.tap(find.text('删除').last, kind: PointerDeviceKind.mouse);
    await settle(tester);
  }

  /// Shift+F10 打开菜单，用键盘选「删除」。
  Future<void> deleteFromMenuByKey(WidgetTester tester) async {
    await press(tester, LogicalKeyboardKey.f10, shift: true);
    await chooseDelete(tester, LogicalKeyboardKey.arrowDown);
  }

  /// 库里还剩几条规则。
  int left() => sl<AppendRuleRepository>().globalRules().length;

  void expectFocusShown(WidgetTester tester, int i) {
    expect(onRow(i), isTrue, reason: '焦点应当落到第 $i 条规则上');
    final shown = tester.getRect(list), at = tester.getRect(row(i));
    expect(at.top >= shown.top - 0.5 && at.bottom <= shown.bottom + 0.5, isTrue, reason: '第 $i 条应当看得见：$at，列表 $shown');
  }

  group('接替的那一行不在屏幕上：滚过去，焦点落上去', () {
    Future<void> away(WidgetTester tester, {required bool toEnd, required int gone}) async {
      final p = position(tester);
      p.jumpTo(toEnd ? p.maxScrollExtent : 0);
      await tester.pumpAndSettle();
      expect(row(gone), findsNothing, reason: '接替的那一行没有建出来（测试的前提）');
    }

    testWidgets('键盘走到靠前的一行，滚到底，按 Delete', (tester) async {
      await pump(tester, 60);
      await walkTo(tester, 3);
      await away(tester, toEnd: true, gone: 4);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await confirmByKey(tester);
      expect(left(), 59);
      expectFocusShown(tester, 4);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expectFocusShown(tester, 5);
    }, variant: desktop);

    testWidgets('鼠标选中靠前的一行，滚到底，点表头的「删除」', (tester) async {
      await pump(tester, 60);
      await click(tester, row(3));
      await away(tester, toEnd: true, gone: 4);
      await click(tester, key('rules-delete-selected'));
      await confirmByMouse(tester);
      expect(left(), 59);
      expectFocusShown(tester, 4);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expectFocusShown(tester, 5);
    }, variant: desktop);

    testWidgets('选中几行一起删：落到这一段后面的一行', (tester) async {
      await pump(tester, 60);
      await walkTo(tester, 3);
      for (var i = 0; i < 3; i++) {
        await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      }
      await away(tester, toEnd: true, gone: 7);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await confirmByKey(tester);
      expect(left(), 56);
      expectFocusShown(tester, 7);
    }, variant: desktop);

    testWidgets('删的是最后一行，滚回了最上面：落到上一行', (tester) async {
      await pump(tester, 60);
      await walkTo(tester, 59);
      await away(tester, toEnd: false, gone: 58);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await confirmByKey(tester);
      expect(left(), 59);
      expectFocusShown(tester, 58);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expectFocusShown(tester, 57);
    }, variant: desktop);
  });

  testWidgets('上面选了很多行一起删：剩下的往上移以后，接替的那一行仍看得见', (tester) async {
    await pump(tester, 60);
    await walkTo(tester, 5);
    for (var i = 0; i < 30; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await confirmByKey(tester);
    expect(left(), 29);
    expectFocusShown(tester, 36);
  }, variant: desktop);

  testWidgets('接替的那一行看得见：列表不滚', (tester) async {
    await pump(tester, 60);
    await walkTo(tester, 20);
    final before = position(tester).pixels;
    position(tester).jumpTo(before + 100);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await confirmByKey(tester);
    expectFocusShown(tester, 21);
    expect(position(tester).pixels, before + 100);
  }, variant: desktop);

  testWidgets('焦点不在要删的行上：列表不滚，焦点不进表', (tester) async {
    await pump(tester, 60);
    await click(tester, row(3), buttons: kSecondaryButton);
    await click(tester, find.text('删除').last);
    await confirmByMouse(tester);
    expect(row(3), findsNothing);
    expect(onRow(4), isFalse);
    expect(position(tester).pixels, 0);
  }, variant: desktop);

  group('删完画不画焦点框', () {
    testWidgets('键盘走到一行，Shift+F10 选「删除」：接替的那一行画着框，接着按 Delete 删它', (tester) async {
      await pump(tester, 4);
      await walkTo(tester, 1);
      expect(ringed(tester, 1), isTrue, reason: '测试的前提');
      await deleteFromMenuByKey(tester);
      await confirmByKey(tester);
      expect(row(1), findsNothing);
      expect(onRow(2), isTrue);
      expect(ringed(tester, 2), isTrue, reason: '一直在用键盘：接替的那一行应当画着焦点框');
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('确认删除'), findsOneWidget, reason: '焦点框看得见，Delete 应当有反应');
    }, variant: desktop);

    testWidgets('键盘走到一行，按 Delete：画着框', (tester) async {
      await pump(tester, 4);
      await walkTo(tester, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await confirmByKey(tester);
      expect(onRow(2), isTrue);
      expect(ringed(tester, 2), isTrue);
    }, variant: desktop);

    testWidgets('鼠标点一行，按 Delete：画着框', (tester) async {
      await pump(tester, 4);
      await click(tester, row(1));
      expect(ringed(tester, 1), isFalse, reason: '测试的前提');
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      await confirmByKey(tester);
      expect(onRow(2), isTrue);
      expect(ringed(tester, 2), isTrue);
    }, variant: desktop);

    for (final (how, delete) in <(String, Future<void> Function(WidgetTester))>[
      (
        '右键菜单',
        (tester) async {
          await click(tester, row(1), buttons: kSecondaryButton);
          await click(tester, find.text('删除').last);
        },
      ),
      (
        '行尾的删除',
        (tester) async {
          // 行尾的键在鼠标停着时才有；和点行的是同一只鼠标
          await tester.sendEventToBinding(
            PointerHoverEvent(device: 1, kind: PointerDeviceKind.mouse, position: tester.getCenter(row(1))),
          );
          await tester.pumpAndSettle();
          await click(tester, find.descendant(of: row(1), matching: find.byIcon(CsIcons.delete)));
        },
      ),
      ('表头的「删除」', (tester) => click(tester, key('rules-delete-selected'))),
    ]) {
      testWidgets('鼠标点一行，再用鼠标从$how删掉：不画框', (tester) async {
        await pump(tester, 4);
        await click(tester, row(1));
        await delete(tester);
        await confirmByMouse(tester);
        expect(row(1), findsNothing);
        expect(onRow(2), isTrue);
        expect(ringed(tester, 2), isFalse, reason: '一直在用鼠标：不应当冒出焦点框');
      }, variant: desktop);
    }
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
}
