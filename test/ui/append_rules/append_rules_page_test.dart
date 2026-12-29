import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'package:clash_sing_app/src/blocs/append_rules/rule_applier.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/close_pages.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/append_rules_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/user_rule_item.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 带一条订阅原始规则的最小配置：用于验证全局规则页不应展示订阅默认规则，
/// 以及订阅规则页仍应展示本订阅原始规则。
const kConfigWithOriginalRule =
    '{"dns":{},"inbounds":[],"outbounds":[{"type":"direct","tag":"direct"}],'
    '"route":{"rules":[{"domain":["original.example.com"],"outbound":"direct"}]}}';

/// 每用例的内存库三件套（db + 两仓库，均在真实事件循环内构建）。
class _Harness {
  _Harness(this.db, this.profiles, this.rules);

  final AppDatabase db;
  final ProfileRepository profiles;
  final AppendRuleRepository rules;
}

void main() {
  var merges = 0;
  // 本文件各用例构建的内存库（tearDown 逐个关闭，避免 drift 并存告警）
  final openedDbs = <AppDatabase>[];

  setUp(() {
    // widget 测试体运行于 FakeAsync 区，真实 IO（临时目录/配置文件写）与
    // drift 就绪链不能在其内推进：MMKV 系存储同步 mock，库与播种数据在各
    // 用例内经 tester.runAsync 于真实事件循环完成（web_import_page_tv_test
    /// 先例同款两侧交替驱动模式）。
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    loadedDefaultRules = null; // 每个用例都从没读过 App 默认规则开始
    // 自动生效只合并配置：不真的合并，数一下次数
    merges = 0;
    RuleApplier.debugMergeOnly = () async => merges++;
  });

  tearDown(() async {
    RuleApplier.debugMergeOnly = null;
    sl.reset();
    // 关闭本用例的内存库：drift 对同类库并存告警，逐用例关闭即不触发
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 构建内存库 + 注册两仓库并等待就绪（仅可在真实事件循环内调用）。
  Future<_Harness> bootstrapDb(WidgetTester tester) async {
    late final _Harness harness;
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'append_rules_page_test',
      );
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      final profiles = ProfileRepository(
        db: db,
        pathOf: testProfilePathOf(tmpDir.path),
      );
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      harness = _Harness(db, profiles, rules);
      openedDbs.add(db);
    });
    return harness;
  }

  /// 交替驱动真实/_fake 事件循环直至条件成立（web_import_page_tv_test 先例）：
  /// 删除落库链经 drift 内部队列在真实事件循环推进，仅 pump 假队列推不动。
  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 100 && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (!condition()) fail('等待超时');
  }

  /// 最近一次 pumpPage 用的 ProfileCubit：记录「让规则生效」被调了几次。
  late _RecordingProfileCubit lastProfileCubit;

  Future<void> pumpPage(
    WidgetTester tester, {
    int? profileId,
    int initialProfileId = 0,
    bool switchScope = false,
    bool inShell = false,
    bool mobileShell = false,
    bool sidebarShell = false,
    Widget? home,
    SubscriptionItemCubit? subscriptionItemCubit,
  }) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = _RecordingProfileCubit(
      vpnBloc: vpnBloc,
      initialProfileId: initialProfileId,
    );
    lastProfileCubit = profileCubit;
    addTearDown(profileCubit.close);
    final itemCubit = subscriptionItemCubit ?? SubscriptionItemCubit();
    addTearDown(itemCubit.close);
    // 页面级 BlocProvider 的 Cubit 构造经 get_it 取依赖（与生产接线一致）
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.isRegistered<ProfileCubit>() ? sl.unregister<ProfileCubit>() : null);
    sl.registerSingleton<SubscriptionItemCubit>(itemCubit);
    addTearDown(() => sl.isRegistered<SubscriptionItemCubit>() ? sl.unregister<SubscriptionItemCubit>() : null);

    await tester.pumpWidget(
      MaterialApp(
        // 和应用根部一样提供 SubscriptionItemCubit：桌面的规则页从它取当前订阅的名字
        home: BlocProvider<SubscriptionItemCubit>.value(
          value: itemCubit,
          child: BlocProvider<ProfileCubit>.value(
          value: profileCubit,
          child: home ?? (mobileShell
              ? MobileShellScope(child: AppendRulesPage(profileId: profileId, switchScope: switchScope, inShell: inShell))
              : sidebarShell
              ? DesktopShellScope(child: AppendRulesPage(profileId: profileId, switchScope: switchScope, inShell: inShell))
              : AppendRulesPage(profileId: profileId, switchScope: switchScope, inShell: inShell)),
          ),
        ),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 撤掉页面和它注册的 Cubit，同一条测试里可以再 pumpPage 一次。
  Future<void> unpump(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await sl.unregister<ProfileCubit>();
    await sl.unregister<SubscriptionItemCubit>();
  }

  testWidgets('底部给悬浮栏留的位置：手机主框架里才留；桌面侧栏里的这一页（没有悬浮栏）不留', (tester) async {
    await bootstrapDb(tester);
    double clearance() => tester.getSize(find.byKey(const ValueKey('rules-bottom-clearance'))).height;

    // 桌面侧栏：inShell 为真，但外面没有手机主框架
    await pumpPage(tester, inShell: true);
    expect(clearance(), 16);
  });

  testWidgets('平板、页面区很宽：内容铺满页面区，右边不空一块', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1064, 752);
    addTearDown(tester.view.reset);
    await bootstrapDb(tester);
    await pumpPage(tester, inShell: true, sidebarShell: true);
    expect(tester.getRect(find.byType(Scaffold)), const Rect.fromLTWH(0, 0, 1064, 752));
    // 标题和侧栏那一项同一个词
    final l10n = S.of(tester.element(find.byType(PageTitle)));
    expect(tester.widget<PageTitle>(find.byType(PageTitle)).title, l10n.appendRules);
  });

  group('换主框架', () {
    // 和真实的主框架一样：分支导航器由 GlobalKey 搬到另一个框架里，这一页的 State 留着
    late ValueNotifier<bool> sidebar;

    Future<void> pumpShell(WidgetTester tester, {required bool startInSidebar}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(startInSidebar ? 1024 : 600, 900);
      addTearDown(tester.view.reset);
      sidebar = ValueNotifier(startInSidebar);
      addTearDown(sidebar.dispose);
      final branch = GlobalKey();
      await pumpPage(
        tester,
        home: ValueListenableBuilder<bool>(
          valueListenable: sidebar,
          builder: (context, on, _) {
            final child = AppendRulesPage(key: branch, inShell: true);
            return on ? DesktopShellScope(child: child) : MobileShellScope(child: child);
          },
        ),
      );
    }

    Future<void> swap(WidgetTester tester) async {
      sidebar.value = !sidebar.value;
      tester.view.physicalSize = Size(sidebar.value ? 1024 : 600, 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 两种框架里都铺满
      expect(
        tester.getRect(find.byType(Scaffold)),
        Rect.fromLTWH(0, 0, sidebar.value ? 1024 : 600, 900),
      );
    }

    for (final startInSidebar in [true, false]) {
      final from = startInSidebar ? '从侧栏框架换到手机框架' : '从手机框架换到侧栏框架';

      testWidgets('$from：添加规则的表单、规则类型和输了一半的内容都还在', (tester) async {
        await bootstrapDb(tester);
        await pumpShell(tester, startInSidebar: startInSidebar);
        await tester.tap(find.byKey(const ValueKey('add-rule')));
        await tester.pumpAndSettle();
        final l10n = S.of(tester.element(find.byType(AppendRulesPage)));
        await tester.tap(find.byKey(const ValueKey('rule-type')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.ruleLabelDomain));
        await tester.pumpAndSettle();
        final input = find.byKey(const ValueKey('rule-value'));
        await tester.enterText(input, 'example.com');
        await tester.pumpAndSettle();

        // 换过去，再换回来
        for (final step in ['换过去', '换回来']) {
          await swap(tester);
          expect(input, findsOneWidget, reason: '$step以后，展开的表单没了');
          expect(tester.widget<TextField>(input).controller!.text, 'example.com', reason: '$step以后，输入的内容没了');
          expect(find.text('${l10n.ruleLabelDomain} · ${l10n.ruleDescDomain}'), findsOneWidget, reason: '$step以后，规则类型变回了默认的');
        }
      });

      testWidgets('$from：多选状态和选中的规则都还在', (tester) async {
        final h = await bootstrapDb(tester);
        await tester.runAsync(() async {
          for (final v in ['a.example.com', 'b.example.com', 'c.example.com']) {
            await h.rules.add(target: 'direct', ruleType: 'domain', value: v);
          }
        });
        await pumpShell(tester, startInSidebar: startInSidebar);
        await tester.tap(find.byKey(const ValueKey('rules-select')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('a.example.com'));
        await tester.tap(find.text('c.example.com'));
        await tester.pumpAndSettle();
        final l10n = S.of(tester.element(find.byType(AppendRulesPage)));

        for (final step in ['换过去', '换回来']) {
          await swap(tester);
          expect(find.byKey(const ValueKey('rules-delete-selected')), findsOneWidget, reason: '$step以后，退出了多选');
          expect(find.text(l10n.rulesSelectedCount(2)), findsOneWidget, reason: '$step以后，选中的规则没了');
        }
      });
    }
  });

  testWidgets('手机主框架、鼠标操作的平台：框架给紧约束还是松约束，页面都铺满', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 752);
    addTearDown(tester.view.reset);
    await bootstrapDb(tester);
    const page = AppendRulesPage(inShell: true);
    const loose = Align(alignment: Alignment.bottomRight, child: page);
    const full = Rect.fromLTWH(0, 0, 1024, 752);

    for (final child in const [page, loose]) {
      await pumpPage(tester, home: MobileShellScope(child: child));
      expect(tester.getRect(find.byType(Scaffold)), full);
      await unpump(tester);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      for (final child in const [page, loose]) {
        await pumpPage(tester, home: DesktopShellScope(child: child));
        expect(tester.getRect(find.byType(Scaffold)), full);
        await unpump(tester);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('从设置页、订阅编辑页进来的那一页不限宽，铺满', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 752);
    addTearDown(tester.view.reset);
    await bootstrapDb(tester);
    for (final page in const [AppendRulesPage(switchScope: true), AppendRulesPage(profileId: 1)]) {
      await pumpPage(tester, home: DesktopShellScope(child: page));
      expect(tester.getRect(find.byType(Scaffold)), const Rect.fromLTWH(0, 0, 1024, 752));
      await unpump(tester);
    }
  });

  testWidgets('底部给悬浮栏留的位置：手机主框架里留出底部栏的高度', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, inShell: true, mobileShell: true);
    expect(tester.getSize(find.byKey(const ValueKey('rules-bottom-clearance'))).height, kBarClearance);
  });

  testWidgets('删除确认对话框可读取 AppendRulesCubit（overlay 上下文回归，全局域）', (
    tester,
  ) async {
    final h = await bootstrapDb(tester);
    await tester.runAsync(
      () => h.rules.add(
        target: 'direct',
        ruleType: 'domain',
        value: 'example.com',
      ),
    );
    await pumpPage(tester);

    // 全局域标题（Task 16：按 profileId 双键切换）
    expect(
      find.text(
        S.of(tester.element(find.byType(AppendRulesPage))).appendRulesGlobalTitle,
      ),
      findsOneWidget,
    );

    // 点一下规则那一块 → 原地展开，里面有「删除」
    await tester.tap(find.text('example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rule-delete')));
    await tester.pumpAndSettle();

    // 对话框内的「删除」按钮需要拿到页面级 Cubit（overlay 无法读祖先 Provider）
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.globalRules().isEmpty);

    // 让「生效」的合并等待走完
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(h.rules.globalRules(), isEmpty);
  });

  testWidgets('自己加的规则用和订阅自带规则同一套叫法（类型名、去向名），不显示存储值', (tester) async {
    final h = await bootstrapDb(tester);
    await tester.runAsync(
      () => h.rules.add(
        target: 'match',
        ruleType: 'domain',
        value: 'shown.example.com',
      ),
    );
    await pumpPage(tester);
    final l10n = S.of(tester.element(find.byType(AppendRulesPage)));

    expect(find.text(l10n.ruleLabelDomain), findsOneWidget);
    expect(find.text(l10n.ruleTargetProxy), findsOneWidget);
    expect(find.text('DOMAIN'), findsNothing);
    expect(find.text('match'), findsNothing);
  });

  testWidgets('点一条规则在原地展开；改去向立即落库并自动生效；没有「应用」按钮', (tester) async {
    final h = await bootstrapDb(tester);
    await tester.runAsync(
      () => h.rules.add(target: 'direct', ruleType: 'domain', value: 'edit.example.com'),
    );
    await pumpPage(tester, initialProfileId: 1);
    final l10n = S.of(tester.element(find.byType(AppendRulesPage)));

    expect(find.byKey(const ValueKey('apply-rules')), findsNothing);
    expect(find.byKey(const ValueKey('rule-edit-target')), findsNothing);

    await tester.tap(find.text('edit.example.com'));
    await tester.pumpAndSettle();
    final grid = find.byKey(const ValueKey('rule-edit-target'));
    expect(grid, findsOneWidget);

    await tester.tap(find.descendant(of: grid, matching: find.text(l10n.block)));
    await tester.pump();
    await waitFor(tester, () => h.rules.globalRules().single.target == 'reject');
    await waitFor(tester, () => merges > 0);

    expect(h.rules.globalRules().single.target, 'reject');
    expect(merges, 1);
    expect(lastProfileCubit.applied, 0, reason: '自动生效不走会重载内核的那条路');
  });

  testWidgets('添加规则展开时，下面第一条自己加的规则是新的一组的开头（上边大圆角）；收起后接回去（上边小圆角）', (tester) async {
    final h = await bootstrapDb(tester);
    await tester.runAsync(() async {
      await h.rules.add(target: 'direct', ruleType: 'domain', value: 'first.example.com');
      await h.rules.add(target: 'direct', ruleType: 'domain', value: 'second.example.com');
    });
    await pumpPage(tester, initialProfileId: 1);
    const outer = Radius.circular(Tiles.outer), inner = Radius.circular(Tiles.inner);
    final ids = h.rules.globalRules().map((e) => e.id).toList();
    // 列表里的顺序：按画面上从上到下
    final tiles = find.byType(UserRuleTile);
    BorderRadius radiusOf(int i) => tester.widget<UserRuleTile>(tiles.at(i)).radius;
    expect(tiles, findsNWidgets(ids.length));

    // 收着：表单那一块和下面的规则连成一组，第一条的上边是小圆角
    expect(radiusOf(0).topLeft, inner);
    expect(radiusOf(0).topRight, inner);
    expect(radiusOf(1).bottomLeft, outer);

    // 展开：表单自己收了尾（去向三格下边是大圆角），后面隔着「添加」。
    // 下面的规则是另一组，第一条是这一组的开头
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(radiusOf(0).topLeft, outer);
    expect(radiusOf(0).topRight, outer);
    expect(radiusOf(0).bottomLeft, inner);
    expect(radiusOf(1).bottomLeft, outer);

    // 收起：接回去
    await tester.tap(find.byKey(const ValueKey('rule-cancel')));
    await tester.pumpAndSettle();
    expect(radiusOf(0).topLeft, inner);
    expect(radiusOf(0).topRight, inner);
  });

  testWidgets('添加规则：点「×」收起时，表单留到收完才撤掉', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('rule-confirm'));
    expect(confirm, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rule-cancel')));
    await tester.pump();
    expect(confirm, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 140));
    expect(confirm, findsOneWidget);
    await tester.pumpAndSettle();
    expect(confirm, findsNothing);
  });

  group('规则页盖在另一页上面', () {
    final input = find.byKey(const ValueKey('rule-value'));
    late S l10n;

    /// 把规则页压在一页空白页上面，返回管着这两页的导航器。
    Future<NavigatorState> pushPage(WidgetTester tester, AppendRulesPage page, {int initialProfileId = 0}) async {
      await pumpPage(tester, home: const SizedBox(), initialProfileId: initialProfileId);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => BlocProvider<ProfileCubit>.value(value: lastProfileCubit, child: page),
        ),
      );
      await tester.pumpAndSettle();
      l10n = S.of(tester.element(find.byType(AppendRulesPage)));
      return navigator;
    }

    Future<void> openForm(WidgetTester tester, [String? text]) async {
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      if (text == null) return;
      await tester.enterText(input, text);
      await tester.pumpAndSettle();
    }

    void expectAsked() =>
        expect(find.text(l10n.discardAddTitle), findsOneWidget, reason: '填了一半的规则，没有先问');

    /// 不问，直接关掉。
    Future<void> expectClosesAtOnce(WidgetTester tester, NavigatorState navigator) async {
      final closed = closePagesAbove(navigator);
      await tester.pumpAndSettle();
      expect(find.text(l10n.discardAddTitle), findsNothing);
      expect(find.byType(AppendRulesPage), findsNothing);
      expect(await closed, isTrue);
    }

    for (final (from, page) in const [
      ('从设置页进来的', AppendRulesPage(switchScope: true)),
      ('从订阅编辑页进来的', AppendRulesPage(profileId: 1)),
    ]) {
      testWidgets('填了一半的规则，$from：关掉盖着的页时先问；继续编辑留在原处，放弃才关', (tester) async {
        await bootstrapDb(tester);
        final navigator = await pushPage(tester, page);
        await openForm(tester, 'example.com');

        final kept = closePagesAbove(navigator);
        await tester.pumpAndSettle();
        expectAsked();
        await tester.tap(find.text(l10n.keepEditing));
        await tester.pumpAndSettle();
        expect(await kept, isFalse);
        expect(tester.widget<TextField>(input).controller!.text, 'example.com');

        final closed = closePagesAbove(navigator);
        await tester.pumpAndSettle();
        expectAsked();
        await tester.tap(find.text(l10n.discard));
        await tester.pumpAndSettle();
        expect(await closed, isTrue);
        expect(find.byType(AppendRulesPage), findsNothing);
      });
    }

    testWidgets('填了一半的规则：系统返回键和左上角返回也先问', (tester) async {
      await bootstrapDb(tester);
      await pushPage(tester, const AppendRulesPage(switchScope: true));
      await openForm(tester, 'example.com');

      for (final back in <Future<void> Function()>[
        () => tester.binding.handlePopRoute(),
        () => tester.tap(find.byIcon(CsIcons.arrowBack)),
      ]) {
        await back();
        await tester.pumpAndSettle();
        expectAsked();
        await tester.tap(find.text(l10n.keepEditing));
        await tester.pumpAndSettle();
        expect(input, findsOneWidget);
      }
    });

    testWidgets('表单收着：不问，直接关', (tester) async {
      await bootstrapDb(tester);
      final navigator = await pushPage(tester, const AppendRulesPage(switchScope: true));
      await expectClosesAtOnce(tester, navigator);
    });

    for (final (name, text) in const [('没有内容', null), ('只有空格', '  '), ('内容又删光了', '')]) {
      testWidgets('表单展开着，$name：不问，直接关', (tester) async {
        await bootstrapDb(tester);
        final navigator = await pushPage(tester, const AppendRulesPage(switchScope: true));
        await openForm(tester, text == '' ? 'example.com' : text);
        if (text == '') {
          await tester.enterText(input, '');
          await tester.pumpAndSettle();
        }
        await expectClosesAtOnce(tester, navigator);
      });
    }

    for (final reopen in [false, true]) {
      testWidgets('填过内容又点「×」收起${reopen ? '，再展开（内容已清空）' : ''}：不问，直接关', (tester) async {
        await bootstrapDb(tester);
        final navigator = await pushPage(tester, const AppendRulesPage(switchScope: true));
        await openForm(tester, 'example.com');
        await tester.tap(find.byKey(const ValueKey('rule-cancel')));
        await tester.pumpAndSettle();
        if (reopen) await openForm(tester);
        await expectClosesAtOnce(tester, navigator);
      });
    }

    testWidgets('填了内容又切换范围：内容跟着过去，关掉前照样先问', (tester) async {
      await bootstrapDb(tester);
      final navigator = await pushPage(tester, const AppendRulesPage(switchScope: true), initialProfileId: 1);
      await openForm(tester, 'example.com');
      await tester.tap(find.text(l10n.appendRulesProfileTitle));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'example.com');
      final closed = closePagesAbove(navigator);
      await tester.pumpAndSettle();
      expectAsked();
      await tester.tap(find.text(l10n.keepEditing));
      await tester.pumpAndSettle();
      expect(await closed, isFalse);
      // 测试环境里，带着焦点的输入框换位置时框架核对读屏信息的断言会失败，和这里要看的无关
    }, semanticsEnabled: false);

    testWidgets('规则已经存下：不问，直接关', (tester) async {
      final h = await bootstrapDb(tester);
      final navigator = await pushPage(tester, const AppendRulesPage(switchScope: true));
      await openForm(tester, 'example.com');
      await tester.tap(find.byKey(const ValueKey('rule-confirm')));
      await waitFor(tester, () => h.rules.globalRules().isNotEmpty);
      await tester.pumpAndSettle();
      await expectClosesAtOnce(tester, navigator);
    });

    testWidgets('主框架里的那一页：填了一半也不拦返回', (tester) async {
      await bootstrapDb(tester);
      final navigator = await pushPage(tester, const AppendRulesPage(inShell: true));
      await openForm(tester, 'example.com');
      await expectClosesAtOnce(tester, navigator);
    });
  });

  testWidgets('删除一条规则后自动生效', (tester) async {
    final h = await bootstrapDb(tester);
    await tester.runAsync(
      () => h.rules.add(target: 'direct', ruleType: 'domain', value: 'gone.example.com'),
    );
    await pumpPage(tester, initialProfileId: 1);

    await tester.tap(find.text('gone.example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rule-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.globalRules().isEmpty);
    await waitFor(tester, () => merges > 0);

    expect(merges, 1);
  });

  group('多选删除', () {
    Future<dynamic> three(WidgetTester tester) async {
      final h = await bootstrapDb(tester);
      await tester.runAsync(() async {
        for (final v in ['a.example.com', 'b.example.com', 'c.example.com']) {
          await h.rules.add(target: 'direct', ruleType: 'domain', value: v);
        }
      });
      await pumpPage(tester, initialProfileId: 1);
      return h;
    }

    testWidgets('选两条一次删掉：只确认一次，只生效一次，没选的那条留着', (tester) async {
      final h = await three(tester);
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      // 多选时点规则是选它，不是展开
      await tester.tap(find.text('a.example.com'));
      await tester.tap(find.text('c.example.com'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rule-delete')), findsNothing);
      final l10n = S.of(tester.element(find.byType(AppendRulesPage)));
      expect(find.text(l10n.rulesSelectedCount(2)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('rules-delete-selected')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.confirmDeleteRules(2)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirm-ok')));
      await tester.pumpAndSettle();
      await waitFor(tester, () => h.rules.globalRules().length == 1);
      await waitFor(tester, () => merges > 0);
      await tester.pump(const Duration(seconds: 1));

      expect([for (final r in h.rules.globalRules()) r.value], ['b.example.com']);
      expect(merges, 1);
      // 删完退出多选
      expect(find.byKey(const ValueKey('rules-delete-selected')), findsNothing);
      expect(find.text('b.example.com'), findsOneWidget);
    });

    testWidgets('全选、取消全选；一条都没选时「删除」点不了', (tester) async {
      final h = await three(tester);
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(AppendRulesPage)));
      await tester.tap(find.byKey(const ValueKey('rules-delete-selected')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirm-ok')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('rules-select-all')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.rulesSelectedCount(3)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rules-select-all')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.rulesSelectedCount(0)), findsOneWidget);
      expect(h.rules.globalRules(), hasLength(3));
    });

    testWidgets('点「完成」退出多选：什么都不删，规则又能展开', (tester) async {
      final h = await three(tester);
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('a.example.com'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rules-delete-selected')), findsNothing);
      await tester.tap(find.text('a.example.com'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rule-delete')), findsOneWidget);
      expect(h.rules.globalRules(), hasLength(3));
    });

    testWidgets('只有一条规则：不出「多选」（单条删除就够）', (tester) async {
      final h = await bootstrapDb(tester);
      await tester.runAsync(() => h.rules.add(target: 'direct', ruleType: 'domain', value: 'only.example.com'));
      await pumpPage(tester, initialProfileId: 1);
      expect(find.byKey(const ValueKey('rules-select')), findsNothing);
    });
  });

  group('按返回', () {
    /// 规则页下面垫一页，看得出有没有真的离开
    Future<Future<void> Function()> pushed(WidgetTester tester, {bool inShell = false}) async {
      final h = await bootstrapDb(tester);
      await tester.runAsync(() async {
        for (final v in ['a.example.com', 'b.example.com']) {
          await h.rules.add(target: 'direct', ruleType: 'domain', value: v);
        }
      });
      final nav = GlobalKey<NavigatorState>();
      await pumpPage(
        tester,
        initialProfileId: 1,
        home: Navigator(
          key: nav,
          onGenerateInitialRoutes: (_, _) => [
            MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('上一页'))),
            MaterialPageRoute<void>(builder: (_) => AppendRulesPage(switchScope: true, inShell: inShell)),
          ],
        ),
      );
      return () async {
        await nav.currentState!.maybePop();
        await tester.pumpAndSettle();
      };
    }

    Future<void> fill(WidgetTester tester, String text) async {
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('rule-value')), text);
      await tester.pumpAndSettle();
    }

    testWidgets('正在多选：先退出多选，再按一次才离开', (tester) async {
      final back = await pushed(tester);
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      await back();
      expect(find.byType(AppendRulesPage), findsOneWidget);
      expect(find.byKey(const ValueKey('rules-delete-selected')), findsNothing);
      await back();
      expect(find.byType(AppendRulesPage), findsNothing);
    });

    testWidgets('正在多选、这一页被别的页盖住（平板打开了日志）：返回不归它管，多选留着', (tester) async {
      final h = await bootstrapDb(tester);
      await tester.runAsync(() async {
        for (final v in ['a.example.com', 'b.example.com']) {
          await h.rules.add(target: 'direct', ruleType: 'domain', value: v);
        }
      });
      final nav = GlobalKey<NavigatorState>();
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await pumpPage(
        tester,
        initialProfileId: 1,
        home: Navigator(
          key: nav,
          onGenerateInitialRoutes: (_, _) => [
            MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('上一页'))),
            MaterialPageRoute<void>(
              builder: (_) => ValueListenableBuilder(
                valueListenable: shown,
                builder: (_, on, child) => TickerMode(enabled: on, child: child!),
                child: const AppendRulesPage(switchScope: true, inShell: true),
              ),
            ),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      final route = ModalRoute.of(tester.element(find.byType(AppendRulesPage)))!;
      expect(route.popDisposition, RoutePopDisposition.doNotPop, reason: '前提：看得见时先退出多选');
      shown.value = false;
      await tester.pumpAndSettle();
      expect(route.popDisposition, RoutePopDisposition.pop);
      shown.value = true;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rules-delete-selected')), findsOneWidget);
    });

    testWidgets('规则填到一半：先问一句；选继续编辑，内容还在；选放弃才离开', (tester) async {
      final back = await pushed(tester);
      await fill(tester, 'half.example');
      await back();
      final l10n = S.of(tester.element(find.byType(AppendRulesPage)));
      expect(find.text(l10n.discardAddTitle), findsOneWidget);
      await tester.tap(find.text(l10n.keepEditing));
      await tester.pumpAndSettle();
      expect(find.text('half.example'), findsOneWidget);

      await back();
      await tester.tap(find.byKey(const ValueKey('confirm-ok')));
      await tester.pumpAndSettle();
      expect(find.byType(AppendRulesPage), findsNothing);
    });

    testWidgets('表单开着但什么都没填、填了又取消：不问，直接离开', (tester) async {
      final back = await pushed(tester);
      await fill(tester, 'half.example');
      await tester.tap(find.byKey(const ValueKey('rule-cancel')));
      await tester.pumpAndSettle();
      await fill(tester, '  ');
      await back();
      expect(find.byType(AppendRulesPage), findsNothing);
    });

    testWidgets('填到一半又去多选：按返回只退出多选，不问', (tester) async {
      final back = await pushed(tester);
      await fill(tester, 'half.example');
      await tester.tap(find.byKey(const ValueKey('rules-select')));
      await tester.pumpAndSettle();
      await back();
      final l10n = S.of(tester.element(find.byType(AppendRulesPage)));
      expect(find.text(l10n.discardAddTitle), findsNothing);
      expect(find.byKey(const ValueKey('rules-delete-selected')), findsNothing);
      expect(find.text('half.example'), findsOneWidget);
    });

    testWidgets('平板侧栏里的规则页：离开时这一页还留着，填到一半也不问', (tester) async {
      final back = await pushed(tester, inShell: true);
      await fill(tester, 'half.example');
      await back();
      expect(find.byKey(const ValueKey('confirm-ok')), findsNothing);
    });
  });

  testWidgets('改的是别的订阅的规则（不是当前选中的订阅）：不为它重启当前连接', (tester) async {
    final h = await bootstrapDb(tester);
    late int other;
    await tester.runAsync(() async {
      other = await h.profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'B', url: 'https://example.com/b'),
        configJson: '{}',
      );
      await h.rules.add(profileId: other, target: 'direct', ruleType: 'domain', value: 'other.example.com');
    });
    // 当前选中的订阅是另一个 id
    await pumpPage(tester, profileId: other, initialProfileId: other + 100);

    await tester.tap(find.text('other.example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rule-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.rulesOf(other).isEmpty);
    await tester.pump(const Duration(seconds: 1));

    expect(lastProfileCubit.applied, 0);
    expect(merges, 0);
  });

  testWidgets('有待生效的改动：顶部有一条不会消失的提示和「重新连接」；点了以后重载，提示消失', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, initialProfileId: 1);
    expect(find.byKey(const ValueKey('rules-pending')), findsNothing);
    // 一页里只有一个深蓝的动作：没有改动时是「+」；有改动时让给「重新连接」，「+」退成中性色
    Color markColor() =>
        (tester.widget<Container>(find.byKey(const ValueKey('add-rule-mark'))).decoration as BoxDecoration).color!;
    Color markInk() => tester
        .widget<Icon>(find.descendant(of: find.byKey(const ValueKey('add-rule-mark')), matching: find.byType(Icon)))
        .color!;
    final pageTone = AppTone.of(tester.element(find.byKey(const ValueKey('add-rule-mark'))));
    expect(markColor(), pageTone.sel);
    expect(markInk(), pageTone.onSel);

    final applier = RuleApplier.of(lastProfileCubit, null);
    applier.pending.value = true;
    await tester.pump();
    // 提示是原地展开的：第一帧高度是 0，走几步才露出来
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('rules-pending')), findsOneWidget);
    // 不会自己消失
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(const ValueKey('rules-pending')), findsOneWidget);

    expect(markColor(), pageTone.page);
    expect(markInk(), pageTone.ink);

    // 「重新连接」是动作类胶囊（高 32、13 号 w700），深蓝底
    final reconnect = tester.widget<Capsule>(find.byKey(const ValueKey('rules-reconnect')));
    expect(reconnect.color, AppTone.of(tester.element(find.byKey(const ValueKey('rules-reconnect')))).sel);
    expect(
      tester
          .widget<Text>(find.descendant(of: find.byKey(const ValueKey('rules-reconnect')), matching: find.byType(Text)))
          .style!
          .fontSize,
      13,
    );
    expect(tester.getSize(find.byKey(const ValueKey('rules-reconnect'))).height, greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(const ValueKey('rules-reconnect')));
    await waitFor(tester, () => merges > 0);
    // 请内核重载以后要等一小段确认时间，没有报错才撤提示
    await tester.pump(RuleApplier.defaultReloadSettle);
    // 提示是原地收起的（280ms）：收完才撤掉
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 这一页的测试没有接内核：点了以后合并一次，没有东西可重载，提示撤掉。
    // 重载命令和等内核确认的部分在 rule_applier_test.dart 里测
    expect(merges, 1);
    expect(find.byKey(const ValueKey('rules-pending')), findsNothing);
  });

  testWidgets('从设置页进来的规则页（不在底部导航里）：有返回键，也能在「全局规则 / 本订阅规则」之间切换', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, initialProfileId: 1, switchScope: true);

    expect(find.byKey(const ValueKey('rule-scope')), findsOneWidget);
    expect(find.byIcon(CsIcons.arrowBack), findsOneWidget);
  });

  testWidgets('看着「本订阅规则」时当前订阅换了（桌面侧栏会留着这一页）：跟着换到新的当前订阅，不停在上一个订阅上', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, profileId: 1, initialProfileId: 1, switchScope: true);
    AppendRulesPageMobile page() => tester.widget<AppendRulesPageMobile>(find.byType(AppendRulesPageMobile));
    expect(page().profileId, 1);

    lastProfileCubit.switchTo(2);
    await tester.pumpAndSettle();
    expect(page().profileId, 2);
  });

  testWidgets('填到一半换范围：表单仍展开着，填的内容还在，加到换过去的那一层', (tester) async {
    final h = await bootstrapDb(tester);
    late int id;
    await tester.runAsync(() async {
      id = await h.profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: '{}',
      );
    });
    await pumpPage(tester, initialProfileId: id, switchScope: true);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('rule-value')), 'example.com');
    await tester.pump();

    final scope = tester.getRect(find.byKey(const ValueKey('rule-scope')));
    await tester.tapAt(Offset(scope.right - scope.width / 4, scope.center.dy));
    await tester.pumpAndSettle();
    expect(tester.widget<AppendRulesPageMobile>(find.byType(AppendRulesPageMobile)).profileId, id);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('rule-value'))).controller!.text, 'example.com');
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(h.rules.globalRules(), isEmpty);
    expect([for (final r in h.rules.rulesOf(id)) r.value], ['example.com']);
  });

  testWidgets('看着「全局规则」时当前订阅换了：不受影响，仍是全局规则', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, initialProfileId: 2, switchScope: true);
    lastProfileCubit.switchTo(3);
    await tester.pumpAndSettle();
    expect(tester.widget<AppendRulesPageMobile>(find.byType(AppendRulesPageMobile)).profileId, isNull);
  });

  testWidgets('自己加的规则值很长：收起时最多两行，展开后显示全文', (tester) async {
    final h = await bootstrapDb(tester);
    final long = '${List.filled(12, 'very-long-label').join('.')}.example.com';
    await tester.runAsync(() => h.rules.add(target: 'direct', ruleType: 'domain', value: long));
    await pumpPage(tester);

    expect(tester.widget<Text>(find.text(long)).maxLines, 2);
    await tester.tap(find.text(long));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(long)).maxLines, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('带 profileId 只显示该订阅层规则，全局层规则不显示', (tester) async {
    final h = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await h.profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
        ),
        configJson: '{}',
      );
      await h.rules.add(
        profileId: profileId,
        target: 'direct',
        ruleType: 'domain',
        value: 'per.example.com',
      );
      await h.rules.add(
        target: 'reject',
        ruleType: 'domain',
        value: 'global.example.com',
      );
    });
    await pumpPage(tester, profileId: profileId);

    // 每订阅域标题（Task 16：按 profileId 双键切换）
    expect(
      find.text(
        S.of(tester.element(find.byType(AppendRulesPage))).appendRulesProfileTitle,
      ),
      findsOneWidget,
    );
    expect(find.text('per.example.com'), findsOneWidget);
    expect(find.text('global.example.com'), findsNothing);
  });

  testWidgets('带 profileId 删除只清该订阅层，全局层不受影响', (tester) async {
    final h = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await h.profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
        ),
        configJson: '{}',
      );
      await h.rules.add(
        profileId: profileId,
        target: 'direct',
        ruleType: 'domain',
        value: 'per.example.com',
      );
      await h.rules.add(
        target: 'reject',
        ruleType: 'domain',
        value: 'global.example.com',
      );
    });
    await pumpPage(tester, profileId: profileId);

    await tester.tap(find.text('per.example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rule-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.rulesOf(profileId).isEmpty);

    // 让「生效」的合并等待走完
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(h.rules.rulesOf(profileId), isEmpty);
    expect(h.rules.globalRules(), hasLength(1));
  });

  testWidgets('全局规则页不显示当前选中订阅的原始规则（回归）', (tester) async {
    final h = await bootstrapDb(tester);
    final itemCubit = SubscriptionItemCubit();
    late int profileId;
    await tester.runAsync(() async {
      profileId = await h.profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
        ),
        configJson: kConfigWithOriginalRule,
      );
      await h.rules.add(
        target: 'reject',
        ruleType: 'domain',
        value: 'global.example.com',
      );
      // 预加载 singBox 和 App 默认规则：若全局页仍回退到选中订阅，原始规则会立即可渲染
      await itemCubit.ensureLoaded(profileId);
      await appDefaultRules();
    });
    expect(itemCubit.state.entryOf(profileId)?.singBox, isNotNull);

    await pumpPage(
      tester,
      initialProfileId: profileId, // 模拟该订阅为当前选中
      subscriptionItemCubit: itemCubit,
    );

    expect(find.text('global.example.com'), findsOneWidget);
    // 全局规则页只展示全局附加规则，不得展示选中订阅的默认/原始规则
    expect(find.text('original.example.com'), findsNothing);
  });

  testWidgets('订阅规则页仍显示本订阅的原始规则', (tester) async {
    final h = await bootstrapDb(tester);
    final itemCubit = SubscriptionItemCubit();
    late int profileId;
    await tester.runAsync(() async {
      profileId = await h.profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
        ),
        configJson: kConfigWithOriginalRule,
      );
      await itemCubit.ensureLoaded(profileId);
    });
    expect(itemCubit.state.entryOf(profileId)?.singBox, isNotNull);

    await pumpPage(
      tester,
      profileId: profileId,
      subscriptionItemCubit: itemCubit,
    );

    final l10n = S.of(tester.element(find.byType(AppendRulesPageMobile)));
    final head = find.text(l10n.builtInRulesCount(1));
    await waitFor(tester, () => head.evaluate().isNotEmpty);
    // 平时只有一行，点开才列出来；再点收起
    expect(find.text('original.example.com'), findsNothing);
    await tester.tap(head);
    await tester.pumpAndSettle();
    expect(find.text('original.example.com'), findsOneWidget);
    await tester.tap(head);
    await tester.pumpAndSettle();
    expect(find.text('original.example.com'), findsNothing);
    expect(find.textContaining(l10n.appDefaultRules(0).split('·').first.trim()), findsNothing);
    expect(find.text(l10n.appDefaultRulesNote), findsNothing);
  });

  testWidgets('订阅的规则没有用上：写明下面是 App 默认规则，不说成订阅自带的', (tester) async {
    final h = await bootstrapDb(tester);
    final itemCubit = SubscriptionItemCubit();
    late int profileId;
    await tester.runAsync(() async {
      // Clash 订阅导入后的配置：规则就是插件模板里的那些
      final template = jsonDecode(await rootBundle.loadString(FlutterSingBoxConstants.templateConfig, cache: false));
      profileId = await h.profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: jsonEncode(template),
      );
      await itemCubit.ensureLoaded(profileId);
    });

    await pumpPage(tester, profileId: profileId, subscriptionItemCubit: itemCubit);
    final l10n = S.of(tester.element(find.byType(AppendRulesPageMobile)));
    final head = find.byKey(const ValueKey('original-rules'));
    await waitFor(tester, () => head.evaluate().isNotEmpty);

    expect(find.descendant(of: head, matching: find.textContaining(l10n.appDefaultRules(0).split('·').first.trim())), findsOneWidget);
    // 收着也写明没用上订阅的规则
    expect(find.text(l10n.appDefaultRulesNote), findsOneWidget);
    await tester.tap(head);
    await tester.pumpAndSettle();
    expect(find.text(l10n.ruleLabelIpIsPrivate), findsOneWidget, reason: '规则仍然列出来');
    expect(find.textContaining(l10n.builtInRulesCount(0).split('·').first.trim()), findsNothing);

    // 再进这一页（或切换范围回来）：第一帧就列出规则，不先空着
    final again = AppendRulesCubit(profileId: profileId);
    addTearDown(again.close);
    expect(again.state.originalRules, isNotEmpty);
    expect(again.state.appDefault, isTrue);
  });

  group('规则选代理组', () {
    String config(List<String> groups) => jsonEncode({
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
      'route': {'final': groups.first, 'rules': <dynamic>[]},
    });

    /// 一个订阅（第一个组是默认代理组）加上几条规则，打开它的规则页。
    Future<(_Harness, int)> open(
      WidgetTester tester,
      List<String> groups, {
      List<String> targets = const [],
      bool global = false,
    }) async {
      final h = await bootstrapDb(tester);
      final itemCubit = SubscriptionItemCubit();
      late int id;
      await tester.runAsync(() async {
        id = await h.profiles.addProfile(
          entry: ProfileEntry(id: 0, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
          configJson: config(groups),
        );
        await itemCubit.ensureLoaded(id);
        for (final (i, target) in targets.indexed) {
          await h.rules.add(
            profileId: global ? null : id,
            target: target,
            ruleType: 'domain',
            value: 'rule$i.example.com',
          );
        }
      });
      await pumpPage(
        tester,
        profileId: global ? null : id,
        initialProfileId: id,
        subscriptionItemCubit: itemCubit,
      );
      return (h, id);
    }

    S l10nOf(WidgetTester tester) => S.of(tester.element(find.byType(AppendRulesPageMobile)));
    final row = find.byKey(const ValueKey('rule-group'));
    Finder cell(String grid, String text) =>
        find.descendant(of: find.byKey(ValueKey(grid)), matching: find.text(text));

    testWidgets('添加规则：选「代理」才出「代理组」一行，默认是默认代理组；选了别的组就存那个组', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b', 'group-c']);
      final l10n = l10nOf(tester);
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      expect(row, findsNothing);

      await tester.tap(cell('rule-target', l10n.ruleTargetProxy));
      await tester.pumpAndSettle();
      expect(find.descendant(of: row, matching: find.text(l10n.ruleGroupDefault('main'))), findsOneWidget);

      await tester.tap(row);
      await tester.pumpAndSettle();
      // 面板里：默认一项、别的组；默认代理组不再单独列一次
      expect(find.text(l10n.ruleGroupDefault('main')), findsNWidgets(2));
      expect(find.text('main'), findsNothing);
      expect(find.text('group-c'), findsOneWidget);
      await tester.tap(find.text('group-b'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: row, matching: find.text('group-b')), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('rule-value')), 'new.example.com');
      await tester.ensureVisible(find.byKey(const ValueKey('rule-confirm')));
      await tester.tap(find.byKey(const ValueKey('rule-confirm')));
      await waitFor(tester, () => h.rules.rulesOf(id).isNotEmpty);
      await tester.pumpAndSettle();
      expect(h.rules.rulesOf(id).single.target, 'match:group-b');
      // 列表里写的是组名，不是「代理」，也不是存储值
      expect(find.descendant(of: find.byType(UserRuleTile), matching: find.text('group-b')), findsOneWidget);
    });

    testWidgets('添加规则：选过组又改成「直连」，存的是直连', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b']);
      final l10n = l10nOf(tester);
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      await tester.tap(cell('rule-target', l10n.ruleTargetProxy));
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('group-b'));
      await tester.pumpAndSettle();
      await tester.tap(cell('rule-target', l10n.direct));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      await tester.enterText(find.byKey(const ValueKey('rule-value')), 'new.example.com');
      await tester.tap(find.byKey(const ValueKey('rule-confirm')));
      await waitFor(tester, () => h.rules.rulesOf(id).isNotEmpty);
      expect(h.rules.rulesOf(id).single.target, 'direct');
    });

    testWidgets('改一条规则：换组、换回默认，都立即落库并生效；再点一次「代理」不丢选好的组', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b', 'group-c'], targets: ['match:group-b']);
      final l10n = l10nOf(tester);
      String saved() => h.rules.rulesOf(id).single.target;
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.ruleTargetProxy));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(saved(), 'match:group-b');
      expect(merges, 0);

      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('group-c'));
      await tester.pumpAndSettle();
      await waitFor(tester, () => saved() == 'match:group-c');
      await waitFor(tester, () => merges == 1);

      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.ruleGroupDefault('main')).last);
      await tester.pumpAndSettle();
      await waitFor(tester, () => saved() == 'match');
      await waitFor(tester, () => merges == 2);
    });

    testWidgets('改一条规则：误点「直连」再点回「代理」，还是原来选的组；收起时那一行的字不变', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b'], targets: ['match:group-b']);
      final l10n = l10nOf(tester);
      String saved() => h.rules.rulesOf(id).single.target;
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.direct));
      await waitFor(tester, () => saved() == 'direct' && find.text(l10n.direct).evaluate().length >= 2);
      // 「代理组」一行正在收起：写的还是原来的组，不先变成默认
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('group-b')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(row, findsNothing);

      await tester.tap(cell('rule-edit-target', l10n.ruleTargetProxy));
      await waitFor(tester, () => saved() != 'direct');
      expect(saved(), 'match:group-b');
      await tester.pumpAndSettle();
    });

    testWidgets('改一条规则：指定的组现在是默认代理组，点「直连」再点回「代理」，仍指定这个组', (tester) async {
      final (h, id) = await open(tester, ['group-b', 'main'], targets: ['match:group-b']);
      final l10n = l10nOf(tester);
      String saved() => h.rules.rulesOf(id).single.target;
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.direct));
      await waitFor(tester, () => saved() == 'direct' && find.text(l10n.direct).evaluate().length >= 2);
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.ruleTargetProxy));
      await waitFor(tester, () => saved() != 'direct');
      expect(saved(), 'match:group-b', reason: '指定的组还在订阅里，不能变成不指定组');
      await tester.pumpAndSettle();
    });

    testWidgets('改一条规则：指定的组订阅里没有了，点「直连」再点回「代理」，存默认代理组', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b'], targets: ['match:gone']);
      final l10n = l10nOf(tester);
      String saved() => h.rules.rulesOf(id).single.target;
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.direct));
      await waitFor(tester, () => saved() == 'direct' && find.text(l10n.direct).evaluate().length >= 2);
      await tester.pumpAndSettle();

      await tester.tap(cell('rule-edit-target', l10n.ruleTargetProxy));
      await waitFor(tester, () => saved() != 'direct');
      expect(saved(), 'match', reason: '不存在的组不再写回去');
      await tester.pumpAndSettle();
    });

    testWidgets('订阅里没有这个组了：写明原因和现在走哪里；组还在的规则不写', (tester) async {
      final (h, id) = await open(tester, ['main', 'group-b'], targets: ['match:gone', 'match:group-b']);
      final l10n = l10nOf(tester);
      expect(find.text(l10n.ruleGroupMissing('gone')), findsOneWidget);
      expect(find.text(l10n.ruleGroupMissing('group-b')), findsNothing);
      expect(find.text(l10n.ruleTargetProxy), findsOneWidget);

      // 展开：「代理组」一行写的是现在实际走的默认代理组
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: row, matching: find.text(l10n.ruleGroupDefault('main'))), findsOneWidget);

      // 选「默认」：就用默认代理组，不再写说明
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.ruleGroupDefault('main')).last);
      await tester.pumpAndSettle();
      await waitFor(tester, () => h.rules.rulesOf(id).first.target == 'match');
      await tester.pumpAndSettle();
      expect(find.text(l10n.ruleGroupMissing('gone')), findsNothing);
    });

    testWidgets('全局规则不能选代理组', (tester) async {
      await open(tester, ['main', 'group-b'], targets: ['match'], global: true);
      final l10n = l10nOf(tester);
      await tester.tap(find.text('rule0.example.com'));
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      await tester.tap(cell('rule-target', l10n.ruleTargetProxy));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    });

    testWidgets('订阅只有一个代理组：没有可选的，不出「代理组」一行', (tester) async {
      await open(tester, ['main'], targets: ['match']);
      await tester.tap(find.text('rule0.example.com'));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    });
  });
}

/// 不真的合并配置、重载内核：只数「让规则生效」被调了几次。
class _RecordingProfileCubit extends ProfileCubit {
  _RecordingProfileCubit({required super.vpnBloc, required super.initialProfileId});

  int applied = 0;

  @override
  Future<void> select(int profileId) async {
    applied++;
  }

  /// 当前订阅换成了 [profileId]（在别的页面上换的）。
  void switchTo(int profileId) => emit(state.copyWith(profileId: profileId));
}
