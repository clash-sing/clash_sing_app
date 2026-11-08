import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 最小可直解的 sing-box JSON（与其他 cubit 测试同款）。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

/// SubscriptionItem 订阅主页链接（webPageUrl 列）渲染测试（Task 17 勘误补列）：
/// 1. 有 webPageUrl 的订阅渲染链接文本（旧交互形态），点按经 url_launcher 打开；
/// 2. 无 webPageUrl（null，本地文件订阅归一结果）不渲染链接。
///
/// testWidgets×drift 模式（subscription_page_personalization_test 先例）：
/// 库构建/播种经 tester.runAsync 于真实事件循环完成，断言用 runAsync + pump 交替驱动。
void main() {
  // 本文件各用例构建的内存库（tearDown 逐个关闭，避免 drift 并存告警）
  final openedDbs = <AppDatabase>[];
  // url_launcher 方法通道 mock 记录的调用（点按链接不真开浏览器）
  final launchedUrls = <String>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    launchedUrls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
            if (call.method.startsWith('canLaunch')) return true;
            // launch 调用的参数是 {'url': ..., ...} Map，取 url 字段记录
            final args = call.arguments;
            launchedUrls.add(
              args is Map ? args['url'].toString() : args.toString(),
            );
            return true;
          },
        );
  });

  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 构建内存库 + 注册仓库并播种一条订阅（仅可在真实事件循环内调用）。
  Future<ProfileRepository> bootstrapDb(
    WidgetTester tester, {
    String? webPageUrl,
  }) async {
    late final ProfileRepository profiles;
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'subscription_item_test',
      );
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      profiles = ProfileRepository(
        db: db,
        pathOf: testProfilePathOf(tmpDir.path),
      );
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      openedDbs.add(db);
      await profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: '订阅A',
          url: 'https://example.com/sub',
          webPageUrl: webPageUrl,
        ),
        configJson: kMinimalConfigJson,
      );
    });
    return profiles;
  }

  Future<void> pumpItem(WidgetTester tester, int profileId) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    final itemCubit = SubscriptionItemCubit();
    addTearDown(itemCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<SubscriptionItemCubit>.value(value: itemCubit),
        ],
        child: MaterialApp(
          home: Scaffold(body: SubscriptionItem(profileId: profileId)),
          // 断言基于渲染文本；delegates 组合与 main.dart 一致（S + Global 系）
          locale: const Locale('zh'),
          localizationsDelegates: [
            S.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
  }

  /// 交替驱动真实/_fake 事件循环直至条件成立（懒加载 _load 在真实事件循环
  /// 读库读文件，仅 pump 假队列推不动）。
  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 100 && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (!condition()) fail('等待超时: 订阅条目懒加载未完成');
  }

  testWidgets('有 webPageUrl 的订阅渲染链接文本，点按经 url_launcher 打开', (
    tester,
  ) async {
    final profiles = await bootstrapDb(
      tester,
      webPageUrl: 'https://panel.example.com',
    );
    final profileId = profiles.getProfiles().single.id;
    await pumpItem(tester, profileId);

    // 懒加载完成标志：订阅名渲染出来
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();

    // 链接文本渲染（旧交互形态：名称下方一行蓝色链接，带稳定 Key 供断言）
    final linkText = find.byKey(const ValueKey('profile_web_page_url'));
    expect(linkText, findsOneWidget);
    expect(find.text('https://panel.example.com'), findsOneWidget);

    // 点按链接：经 url_launcher 打开订阅主页
    await tester.tap(linkText);
    await tester.pump();
    expect(launchedUrls, contains('https://panel.example.com'));
  });

  testWidgets('无 webPageUrl（null）的订阅不渲染链接行', (tester) async {
    final profiles = await bootstrapDb(tester); // webPageUrl 缺省 null
    final profileId = profiles.getProfiles().single.id;
    await pumpItem(tester, profileId);

    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();

    // 条目本体渲染正常，但链接行（带稳定 Key）不渲染
    expect(find.text('订阅A'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_web_page_url')), findsNothing);
  });
}
