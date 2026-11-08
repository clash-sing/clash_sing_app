import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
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
  });

  tearDown(() async {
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
    if (!condition()) fail('等待超时: 删除落库未完成');
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    int? profileId,
    int initialProfileId = 0,
    SubscriptionItemCubit? subscriptionItemCubit,
  }) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(
      vpnBloc: vpnBloc,
      initialProfileId: initialProfileId,
    );
    addTearDown(profileCubit.close);
    final itemCubit = subscriptionItemCubit ?? SubscriptionItemCubit();
    addTearDown(itemCubit.close);
    // 页面级 BlocProvider 的 Cubit 构造经 get_it 取依赖（与生产接线一致）
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());
    sl.registerSingleton<SubscriptionItemCubit>(itemCubit);
    addTearDown(() => sl.unregister<SubscriptionItemCubit>());

    await tester.pumpWidget(
      MaterialApp(
        home: AppendRulesPage(profileId: profileId),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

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

    // 选中规则 → 顶部出现删除按钮
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    // 对话框内的「删除」按钮需要拿到页面级 Cubit（overlay 无法读祖先 Provider）
    await tester.tap(find.text(S.of(tester.element(find.byType(AppendRulesPage))).delete));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.globalRules().isEmpty);

    expect(tester.takeException(), isNull);
    expect(h.rules.globalRules(), isEmpty);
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

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.of(tester.element(find.byType(AppendRulesPage))).delete));
    await tester.pumpAndSettle();
    await waitFor(tester, () => h.rules.rulesOf(profileId).isEmpty);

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
      // 预加载 singBox：若全局页仍回退到选中订阅，原始规则会立即可渲染
      await itemCubit.ensureLoaded(profileId);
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

    expect(find.text('original.example.com'), findsOneWidget);
  });
}
