import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 订阅编辑页「个性化设置」区测试（Task 15）：
/// 1. 编辑模式（profileId != null）渲染 UA / 测速 URL / 证书校验三态与
///    「本订阅的附加规则」入口，且编辑值回显；
/// 2. 新建模式不渲染个性化区；
/// 3. 切回「跟随全局」后保存，allowInsecure 列写 NULL 回退全局。
///
/// testWidgets×drift 模式（append_rules_page_test 先例）：库构建/播种经
/// tester.runAsync 于真实事件循环完成，断言用 runAsync + pump 交替驱动。
void main() {
  // 本文件各用例构建的内存库（tearDown 逐个关闭，避免 drift 并存告警）
  final openedDbs = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 构建内存库 + 注册两仓库并等待就绪（仅可在真实事件循环内调用）。
  Future<ProfileRepository> bootstrapDb(WidgetTester tester) async {
    late final ProfileRepository profiles;
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'subscription_page_test',
      );
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      profiles = ProfileRepository(
        db: db,
        pathOf: testProfilePathOf(tmpDir.path),
      );
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      openedDbs.add(db);
    });
    return profiles;
  }

  Future<void> pumpPage(WidgetTester tester, {int? profileId}) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    // profileId 0 ≠ 待编辑行：编辑保存不触发「选中订阅 sync」网络重抓分支
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());

    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionPage(profileId: profileId),
        // 本文件断言简体中文文案（Task 16 起标签来自 l10n），显式固定
        // locale=zh，避免测试宿主默认 locale（en_US）导致断言漂移；
        // delegates 组合与 main.dart 一致（S + GlobalMaterial 系）
        locale: const Locale('zh'),
        localizationsDelegates: [
          S.delegate,
          // 与 main.dart 同款：material_ui 自带的 GlobalMaterialLocalizations
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 交替驱动真实/_fake 事件循环直至条件成立（删除落库链经 drift 内部队列
  /// 在真实事件循环推进，仅 pump 假队列推不动）。
  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 100 && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (!condition()) fail('等待超时: 保存落库未完成');
  }

  testWidgets('编辑模式渲染个性化三控件与附加规则入口，编辑值回显', (tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
          userAgent: 'ProfileUA',
          testUrl: 'https://p.example/latency',
          allowInsecure: true,
        ),
        configJson: '{}',
      );
    });
    await pumpPage(tester, profileId: profileId);

    // 个性化区标题 + 三控件标签（文案经 l10n 键渲染，locale 已固定 zh）
    expect(find.text('个性化设置'), findsOneWidget);
    expect(find.text('User-Agent'), findsOneWidget);
    // 标签复用全局页的 testUrl 键，措辞统一为「测试 URL」
    expect(find.text('测试 URL'), findsOneWidget);
    expect(find.text('跳过证书校验'), findsOneWidget);
    // 规则入口
    expect(find.text('本订阅的附加规则'), findsOneWidget);

    // 编辑值回显：UA 与测速 URL 文本框内容来自行内定制值
    expect(find.text('ProfileUA'), findsOneWidget);
    expect(find.text('https://p.example/latency'), findsOneWidget);

    // 三态改为下拉（首页代理组同款）：三选项齐备，行内 allowInsecure=true
    // 经 initPersonalization 进 Cubit 状态（下拉选中值由该值驱动）
    final allowInsecureDropdown = tester.widget<DropdownButton<bool?>>(
      find.byType(DropdownButton<bool?>),
    );
    expect(allowInsecureDropdown.items, hasLength(3));
    expect(allowInsecureDropdown.value, isTrue);
    final cubitState = tester
        .element(find.text('个性化设置'))
        .read<AddSubscriptionCubit>()
        .state;
    expect(cubitState.allowInsecure, isTrue);

    // 占位文案显示当前全局回退值：全局未设 UA → 提示「跟随全局」（与单选项
    // 文案同串，经 InputDecoration 精确断言）；测速 URL → 插件默认值
    final uaField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'User-Agent'),
    );
    expect(uaField.decoration?.hintText, '跟随全局');
    expect(find.text(FlutterSingBoxConstants.defaultTestUrl), findsOneWidget);
  });

  testWidgets('新建模式不渲染个性化区', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, profileId: null);

    expect(find.text('个性化设置'), findsNothing);
    expect(find.text('本订阅的附加规则'), findsNothing);
    expect(find.byType(DropdownButton<bool?>), findsNothing);
  });

  testWidgets('切回跟随全局后保存，allowInsecure 写 NULL 回退全局', (tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
          userAgent: 'ProfileUA',
          allowInsecure: true,
        ),
        configJson: '{}',
      );
    });
    await pumpPage(tester, profileId: profileId);

    // 当前三态选中「开启」（行内 allowInsecure=true），经下拉切回「跟随全局」后保存
    final cubit = tester
        .element(find.text('个性化设置'))
        .read<AddSubscriptionCubit>();
    expect(cubit.state.allowInsecure, isTrue);

    await tester.tap(find.byType(DropdownButton<bool?>));
    await tester.pumpAndSettle();
    // 菜单项渲染在 overlay 中（按钮内也保有同名项），取树序最后的菜单项
    await tester.tap(find.text('跟随全局').last);
    await tester.pumpAndSettle();
    expect(cubit.state.allowInsecure, isNull);
    await tester.tap(find.byIcon(Icons.save));
    await waitFor(
      tester,
      () => profiles.getProfile(profileId)?.allowInsecure == null,
    );

    final row = profiles.getProfile(profileId)!;
    expect(row.allowInsecure, isNull); // 回退全局
    expect(row.userAgent, 'ProfileUA'); // 未动的字段保留
  });
}
