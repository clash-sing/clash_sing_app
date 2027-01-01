import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:go_router/go_router.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import 'subscription_row_harness.dart' show hoverSubscriptionRow, subscriptionRow;

/// 最小可直解的 sing-box JSON（与其他 cubit 测试同款）。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

/// SubscriptionItem 订阅主页链接（webPageUrl 列）渲染测试（Task 17）：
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

  Future<SubscriptionItemCubit> pumpItem(
    WidgetTester tester,
    int profileId, {
    ProfileFetcher? fetcher,
    bool? current,
    VoidCallback? onTap,
  }) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    final itemCubit = SubscriptionItemCubit(fetcher: fetcher);
    addTearDown(itemCubit.close);
    sl.registerSingleton<VpnBloc>(vpnBloc);
    sl.registerSingleton<ProfileCubit>(profileCubit);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<SubscriptionItemCubit>.value(value: itemCubit),
        ],
        child: MaterialApp(
          // 与生产一致：SnackBarUtil 通过全局 key 找 ScaffoldMessenger
          scaffoldMessengerKey: scaffoldMessengerKey,
          // 放在可滚动的列里（和它在列表里一样，高度不受限）：按内容定高，不被撑满整屏
          home: Scaffold(
            body: SingleChildScrollView(
              child: current == null
                  ? subscriptionRow(profileId, onTap: onTap)
                  : SubscriptionItem(profileId: profileId, current: current, onTap: () {}),
            ),
          ),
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
    return itemCubit;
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

  testWidgets('有 webPageUrl 的订阅：「…」里有订阅主页，点按经 url_launcher 打开', (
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

    // 订阅主页收在右上角的「…」里（带稳定 Key 供断言）
    await tester.tap(find.byKey(const ValueKey('subscription_more')));
    await tester.pumpAndSettle();
    final linkText = find.byKey(const ValueKey('profile_web_page_url'));
    expect(linkText, findsOneWidget);
    // 主行写这一行是做什么的，网址在副行
    final l10n = S.of(tester.element(linkText));
    expect(find.descendant(of: linkText, matching: find.text(l10n.a11yOpenSubscriptionSite)), findsOneWidget);
    expect(find.descendant(of: linkText, matching: find.text('https://panel.example.com')), findsOneWidget);

    // 点按链接：经 url_launcher 打开订阅主页
    await tester.tap(linkText);
    await tester.pump();
    expect(launchedUrls, contains('https://panel.example.com'));
  });

  testWidgets('无 webPageUrl（null）的订阅：「…」里没有订阅主页', (tester) async {
    final profiles = await bootstrapDb(tester); // webPageUrl 缺省 null
    final profileId = profiles.getProfiles().single.id;
    await pumpItem(tester, profileId);

    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();

    expect(find.text('订阅A'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('subscription_more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile_web_page_url')), findsNothing);
  });

  testWidgets('鼠标操作的平台：「…」在旁边弹出菜单，不从底部升起面板；菜单里有更新、编辑、删除', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      await pumpItem(tester, id);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await hoverSubscriptionRow(tester, find.text('订阅A'));
      await tester.tap(find.byKey(const ValueKey('subscription_more')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      final l10n = S.of(tester.element(find.text('订阅A').first));
      for (final label in [l10n.syncSubscription, l10n.editSubscription, l10n.deleteSubscription]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：在订阅这一行上点右键，弹出和「…」同一份菜单', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      await pumpItem(tester, id);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('订阅A').first),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.text('订阅A').first));
      for (final label in [l10n.syncSubscription, l10n.editSubscription, l10n.deleteSubscription]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：右键菜单和「…」菜单的每一项都一样，按顺序是更新、编辑、复制链接、订阅主页、删除', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final profiles = await bootstrapDb(tester, webPageUrl: 'https://panel.example.com');
      final id = profiles.getProfiles().single.id;
      await pumpItem(tester, id);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.text('订阅A').first));
      List<String?> menuLabels() => tester
          .widgetList<Text>(find.descendant(of: find.byType(PopupMenuItem<int>), matching: find.byType(Text)))
          .map((text) => text.data)
          .toList();

      await hoverSubscriptionRow(tester, find.text('订阅A'));
      await tester.tap(find.byKey(const ValueKey('subscription_more')));
      await tester.pumpAndSettle();
      final fromMore = menuLabels();
      expect(fromMore, [
        l10n.syncSubscription,
        l10n.editSubscription,
        l10n.copyLink,
        '${l10n.a11yOpenSubscriptionSite}（panel.example.com）',
        l10n.deleteSubscription,
      ]);
      // 关掉这一份（点菜单外面），再用右键打开
      await tester.tapAt(const Offset(4, 596));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<int>), findsNothing);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('订阅A').first),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(menuLabels(), fromMore);

      // 订阅主页那一项打开的是这个订阅的主页
      await tester.tap(find.textContaining('panel.example.com'));
      await tester.pumpAndSettle();
      expect(launchedUrls, ['https://panel.example.com']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('订阅条目用和首页同一套两格读数', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    await pumpItem(tester, id);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    expect(find.byType(SubscriptionReadout), findsOneWidget);
  });

  testWidgets('读屏：订阅块读成一句话；「…」仍是单独的一个按钮，名称里带订阅名', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    await pumpItem(tester, id);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();

    final tile = tester.getSemantics(find.byType(SubscriptionItem));
    // 一句话，用「，」连，不是按换行拼的大小字
    expect(tile.label, startsWith('订阅A，'));
    expect(tile.label.contains('\n'), isFalse);
    expect(tile.label.contains('更多操作'), isFalse, reason: '「…」不并进订阅块里');

    final more = tester.getSemantics(find.bySemanticsLabel('订阅A，更多操作'));
    expect(more.label, '订阅A，更多操作');
    expect(more.id == tile.id, isFalse, reason: '是另一个语义节点');
    expect(more, matchesSemantics(label: '订阅A，更多操作', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true));
  });

  testWidgets('读屏：「…」里的订阅主页那一行读「打开订阅主页」加网址，不是只读网址', (tester) async {
    final profiles = await bootstrapDb(tester, webPageUrl: 'https://panel.example.com');
    final id = profiles.getProfiles().single.id;
    await pumpItem(tester, id);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('subscription_more')));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byKey(const ValueKey('profile_web_page_url'))).label,
      '打开订阅主页，https://panel.example.com',
    );
  });

  testWidgets('手动更新失败的提示条用下载错误自己的那句话（接收超时和连接超时是两句，TV、桌面和手机一样）', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    final cubit = await pumpItem(
      tester,
      id,
      fetcher: (profile) async => throw DioException(
        requestOptions: RequestOptions(path: 'https://example.com/sub'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.runAsync(() => cubit.sync(id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final zh = lookupS(const Locale('zh'));
    expect(find.text(zh.errSubscriptionReceiveTimeout), findsOneWidget);
    // 条目里那一行仍是类别
    expect(find.byKey(const ValueKey('subscription_failure')), findsOneWidget);
  });

  testWidgets('更新失败：条目里留一行「更新失败：原因」和「重试」；重试期间这一行不收起；下一次成功才撤掉', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    var calls = 0;
    // 每一次抓取由测试决定什么时候、怎样结束。Completer 要在真实的事件循环里建（runAsync 里）：
    // 在测试的假时钟里建的，完成它的回调排在假时钟的队列里，runAsync 里等不到
    Future<Completer<SubscriptionFetchResult>> newFetch() async =>
        (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    var next = await newFetch();
    final cubit = await pumpItem(
      tester,
      id,
      fetcher: (profile) {
        calls++;
        return next.future;
      },
    );
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    final failureLine = find.byKey(const ValueKey('subscription_failure'));
    final retry = find.byKey(const ValueKey('subscription_failure_action'));
    expect(failureLine, findsNothing);

    // 第一次：超时
    late Future<bool> syncing;
    await tester.runAsync(() async {
      syncing = cubit.sync(id, silent: true);
      // 等抓取真的发出去了再让它失败（否则这个错误没有人接）
      while (calls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      next.completeError(TimeoutException('slow'));
      await syncing;
    });
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(SubscriptionItem)));
    final line = l10n.syncFailedBecause(l10n.syncFailureTimeout);
    expect(line, '更新失败：超时');
    expect(find.text(line), findsOneWidget);
    expect(cubit.state.entryOf(id)!.failure, SyncFailure.timeout);
    // 读屏的一句话里也有原因
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^订阅A，更新失败'))).label, contains(line));
    // 「重试」可点的范围不小于 48
    expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(retry).width, greaterThanOrEqualTo(48));
    final heightWithLine = tester.getSize(find.byType(SubscriptionItem)).height;

    // 点「重试」：抓取挂着的这段时间里，那一行不收起（收起再展开，条目高度来回跳，
    // 「重试」还会从手指底下消失），「重试」不能再点
    next = await newFetch();
    await tester.tap(retry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 2);
    expect(cubit.state.entryOf(id)!.syncStatus, SyncStatus.loading);
    expect(find.text(line), findsOneWidget);
    expect(tester.getSize(find.byType(SubscriptionItem)).height, heightWithLine);
    await tester.tap(retry, warnIfMissed: false);
    await tester.pump();
    expect(calls, 2, reason: '重试期间再点不该再发一次');
    expect(tester.getSemantics(retry), matchesSemantics(label: '重试，订阅A', isButton: true, hasEnabledState: true, isEnabled: false));

    // 这一次成功：那一行撤掉，条目上不再记着失败
    await tester.runAsync(() async {
      next.complete(
        SubscriptionFetchResult(
          singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
          name: '订阅A',
          outboundsCount: 0,
          lastUpdated: DateTime(2026, 11, 18).millisecondsSinceEpoch,
          subscribeUrl: 'https://example.com/sub',
          webPageUrl: '',
          isLocalFile: false,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitFor(tester, () => cubit.state.entryOf(id)?.syncStatus == SyncStatus.success);
    await tester.pumpAndSettle();
    expect(cubit.state.entryOf(id)!.failure, isNull);
    expect(failureLine, findsNothing);
    expect(find.text(line), findsNothing);
  });

  /// 让这一个订阅的更新以 [error] 失败，回到稳定的画面。
  Future<SubscriptionItemCubit> failWith(
    WidgetTester tester,
    Object error, {
    bool toast = false,
    VoidCallback? onTap,
  }) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    final cubit = await pumpItem(tester, id, fetcher: (profile) async => throw error, onTap: onTap);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.runAsync(() => cubit.sync(id, toast: toast));
    await tester.pump();
    return cubit;
  }

  final action = find.byKey(const ValueKey('subscription_failure_action'));

  testWidgets('更新还没有回来时又点了「重试」：不把这个订阅设为当前', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    var used = 0;
    var hang = false;
    final pending = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    final cubit = await pumpItem(
      tester,
      id,
      fetcher: (profile) async => hang ? await pending.future : throw TimeoutException('slow'),
      onTap: () => used++,
    );
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.runAsync(() => cubit.sync(id, silent: true));
    await tester.pumpAndSettle();

    hang = true;
    await tester.tap(action);
    await tester.pump(const Duration(milliseconds: 400));
    expect(cubit.state.entryOf(id)!.syncStatus, SyncStatus.loading);
    expect(used, 0);

    await tester.tap(action, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(used, 0);

    await tester.runAsync(() async {
      pending.completeError(TimeoutException('slow'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  });

  testWidgets('失败行的样子：红字前面有失败的标志；右上角仍是「…」，名称不带「更新失败」', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(SubscriptionItem)));
    final line = find.byKey(const ValueKey('subscription_failure'));
    expect(find.descendant(of: line, matching: find.byIcon(CsIcons.syncProblem)), findsOneWidget);
    final more = find.byKey(const ValueKey('subscription_more'));
    expect(find.descendant(of: more, matching: find.byIcon(CsIcons.moreHoriz)), findsOneWidget);
    expect(find.descendant(of: more, matching: find.byIcon(CsIcons.syncProblem)), findsNothing);
    // 名称就是「订阅名，更多操作」，前面不带「更新失败」
    expect(find.bySemanticsLabel(l10n.a11yMoreActionsFor('订阅A')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('更新失败.*更多操作')), findsNothing);
    // 字号：原因 12，动作 13 粗体
    expect(tester.widget<Text>(find.text('更新失败：超时')).style!.fontSize, 12);
    final label = tester.widget<Text>(find.descendant(of: action, matching: find.text(l10n.retry)));
    expect(label.style!.fontSize, 13);
    expect(label.style!.fontWeight, FontWeight.w700);
  });

  testWidgets('失败行不把条目撑得松松的：动作看得见的胶囊高约 32、可点 48，胶囊下面的留白和平时一样是 14', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    final cubit = await pumpItem(tester, id, fetcher: (profile) async => throw TimeoutException('slow'));
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    final item = find.byType(SubscriptionItem);
    final before = tester.getSize(item).height;

    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(action).width, greaterThanOrEqualTo(48));
    final capsule = find.descendant(of: action, matching: find.byKey(const ValueKey('subscription_failure_capsule')));
    expect(tester.getSize(capsule).height, closeTo(32, 1));
    expect(tester.getRect(item).bottom - tester.getRect(capsule).bottom, closeTo(14, 0.5));
    // 多出来的是一行说明和一行动作：动作的可点范围伸进条目原来的内边距，不再另加留白
    final reason = tester.getRect(find.text('更新失败：超时'));
    expect(tester.getSize(item).height - before, closeTo(reason.height + 48, 0.5));
  });

  final help = find.byKey(const ValueKey('subscription_failure_help'));

  testWidgets('失败行里有「查看解决办法」：点它打开对应的帮助页，不把这个订阅设为当前、也不重新更新', (tester) async {
    var selected = 0;
    final cubit = await failWith(tester, TimeoutException('slow'), onTap: () => selected++);
    await tester.pumpAndSettle();
    expect(find.descendant(of: help, matching: find.text('查看解决办法')), findsOneWidget);
    expect(tester.getSize(help).height, greaterThanOrEqualTo(48));
    final status = cubit.state.items.values.single.syncStatus;

    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(launchedUrls, ['https://clashsing.com/docs/help/server-no-response/']);
    expect(cubit.state.items.values.single.syncStatus, status);
    expect(selected, 0);

    // 可点的只有这一行字：红字不是链接的样子，点它仍是整块的「设为当前」；动作右边空着的地方也是
    await tester.tap(find.text('更新失败：超时'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    final right = tester.getRect(find.byKey(const ValueKey('subscription_failure_copy'))).right;
    expect(tester.getRect(action).left - right, greaterThan(16));
    await tester.tapAt(Offset((right + tester.getRect(action).left) / 2, tester.getCenter(help).dy));
    await tester.pumpAndSettle();
    expect(selected, 2);
    expect(launchedUrls, hasLength(1));
  });

  testWidgets('订阅里没有能用的节点：说明会折行，只有「查看解决办法」「复制问题」可点；点红字仍是设为当前', (tester) async {
    var selected = 0;
    await failWith(tester, Exception('Invalid nodes cannot be skipped: no usable proxy outbound left (skipped: node-a (vless): invalid uuid)'), onTap: () => selected++);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('没有能用的节点'));
    await tester.pumpAndSettle();
    expect(launchedUrls, isEmpty);
    expect(selected, 1);
  });

  final copy = find.byKey(const ValueKey('subscription_failure_copy'));

  testWidgets('失败行里有「复制问题」：复制这一次失败的说明，不带订阅的链接和名字；不打开网页、不设为当前', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    var selected = 0;
    await failWith(tester, TimeoutException('slow'), onTap: () => selected++);
    await tester.pumpAndSettle();
    expect(find.descendant(of: copy, matching: find.text('复制问题')), findsOneWidget);
    // 和「查看解决办法」一样，字后面有图标，看得出点了会做什么
    final copyIcon = find.descendant(of: copy, matching: find.byIcon(CsIcons.contentCopy));
    expect(tester.widget<Icon>(copyIcon).color, tester.widget<Text>(find.text('复制问题')).style!.color);
    expect(tester.getRect(copyIcon).left, greaterThan(tester.getRect(find.text('复制问题')).right));
    expect(tester.getSize(copy).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(copy).width, greaterThanOrEqualTo(48));
    // 有底色的胶囊，和「重试」同一种底、同一个高度：看得出能点
    Finder body(Finder of) => find.descendant(of: of, matching: find.byWidgetPredicate((w) => w is Container && w.decoration is ShapeDecoration));
    Color fill(Finder of) => (tester.widget<Container>(body(of)).decoration! as ShapeDecoration).color!;
    expect(fill(copy), fill(action));
    expect(fill(copy).a, greaterThan(0));
    expect(tester.getSize(body(copy)).height, tester.getSize(body(action)).height);
    // 和「查看解决办法」同一行，不挨在一起
    expect(tester.getCenter(copy).dy, tester.getCenter(help).dy);
    final link = tester.getRect(find.descendant(of: help, matching: find.byIcon(CsIcons.openInNew)));
    final label = tester.getRect(find.text('复制问题'));
    expect(label.left - link.right, greaterThanOrEqualTo(12));
    // 手指落在两处中间，不会把这个订阅设为当前
    await tester.tapAt(Offset((link.right + label.left) / 2, label.center.dy));
    await tester.pump();
    expect(selected, 0);
    launchedUrls.clear();

    await tester.tap(copy);
    await tester.pump();
    expect(copied.single, allOf(contains('写着「更新失败：超时」'), contains('/docs/help/server-no-response/')));
    expect(copied.single, isNot(contains('example.com')));
    expect(copied.single, isNot(contains('订阅A')));
    expect(find.text('已复制，可以粘贴去问 AI'), findsOneWidget);
    expect(launchedUrls, isEmpty);
    expect(selected, 0);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('节点不能用：复制的文字里没有节点名', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await failWith(
      tester,
      Exception('Invalid nodes cannot be skipped: route.final references node: node-a (skipped: node-a (vless): invalid uuid)'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('node-a'), findsOneWidget);
    await tester.tap(copy);
    await tester.pump();
    expect(copied.single, contains('更新失败：'));
    expect(copied.single, isNot(contains('node-a')));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('读屏：「复制问题」是单独的一项，名称里带订阅名；键盘焦点的描边用字色', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(copy), isSemantics(label: '复制问题，订阅A', hasTapAction: true, isButton: true));
    expect(tester.widget<Capsule>(copy).focusColor, tester.widget<Text>(find.text('复制问题')).style!.color);
  });

  testWidgets('键盘焦点停在「查看解决办法」上时描边用字色：深蓝块的底色和默认的描边同色，看不见', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('查看解决办法'));
    expect(tester.widget<Capsule>(help).focusColor, text.style!.color);
  });

  testWidgets('「重试」的右边和右上角「…」的圆对齐', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    // 「…」看得见的圆宽 28，在 48 的可点范围正中
    final circle = tester.getCenter(find.bySemanticsLabel('订阅A，更多操作')).dx + 14;
    expect(tester.getRect(find.byKey(const ValueKey('subscription_failure_capsule'))).right, closeTo(circle, 0.5));
  });

  testWidgets('键盘焦点停在「重试」上时描边也用字色，和同一行的另外两颗一样', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('重试'));
    expect(tester.widget<Capsule>(find.byKey(const ValueKey('subscription_failure_action'))).focusColor, text.style!.color);
  });

  testWidgets('字号 1.3 倍：失败的红字和上面那一行之间仍有空隙；失败标志和红字在同一行', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    final reason = tester.getRect(find.text('更新失败：超时'));
    expect(reason.top - tester.getRect(find.textContaining('个节点')).bottom, greaterThanOrEqualTo(8));
    final icon = tester.getRect(find.byIcon(CsIcons.syncProblem));
    expect(icon.center.dy, closeTo(reason.center.dy, 0.5));
  });

  testWidgets('读屏：「查看解决办法」是单独的一项，名称里带订阅名', (tester) async {
    await failWith(tester, TimeoutException('slow'));
    await tester.pumpAndSettle();
    // 看得见的人有外链图标；读屏说出点了会去浏览器
    expect(
      tester.getSemantics(help),
      isSemantics(label: '查看解决办法，订阅A', hasTapAction: true, onTapHint: '用浏览器打开'),
    );
  });

  testWidgets('鼠标操作的平台：失败行里没有「查看解决办法」（帮助页写的是安卓上的步骤）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await failWith(tester, TimeoutException('slow'));
      await tester.pumpAndSettle();
      expect(find.text('更新失败：超时'), findsOneWidget);
      expect(help, findsNothing);
      expect(find.text('复制问题'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('链接失效（404）：给「编辑」（超时给「重试」、证书校验没过给「证书设置」各有一条）', (tester) async {
    DioException http(int code) {
      final req = RequestOptions(path: 'https://example.com/sub');
      return DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(requestOptions: req, statusCode: code),
      );
    }

    await failWith(tester, http(404));
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(SubscriptionItem)));
    expect(find.descendant(of: action, matching: find.text(l10n.syncActionEdit)), findsOneWidget);
    expect(tester.getSemantics(action).label, '${l10n.syncActionEdit}，订阅A');
  });

  testWidgets('证书校验没过：给「证书设置」（去这个订阅自己的「允许不安全连接」，不是全局设置）', (tester) async {
    final req = RequestOptions(path: 'https://example.com/sub');
    await failWith(
      tester,
      DioException(
        requestOptions: req,
        type: DioExceptionType.unknown,
        error: const HandshakeException('CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate'),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(SubscriptionItem)));
    expect(find.descendant(of: action, matching: find.text(l10n.syncActionCertificate)), findsOneWidget);
  });

  testWidgets('在订阅页上发起的更新失败：只留条目里那一行，不再弹同一句提示条；别处发起的才弹', (tester) async {
    final cubit = await failWith(tester, TimeoutException('slow'), toast: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('更新失败：超时'), findsOneWidget);
    // 条目里的「重试」也是在这一页上发起的
    await tester.tap(action);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsNothing);

    // 默认（别的页面发起、不是静默）：弹
    final id = cubit.state.items.keys.single;
    await tester.runAsync(() => cubit.sync(id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('当前订阅（深蓝底）更新失败：红字用深蓝底上对比度够的那个红', (tester) async {
    final profiles = await bootstrapDb(tester);
    final id = profiles.getProfiles().single.id;
    final cubit = await pumpItem(tester, id, fetcher: (profile) async => throw TimeoutException('slow'), current: true);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    await tester.runAsync(() => cubit.sync(id, silent: true));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(SubscriptionItem)));
    expect(tester.widget<Text>(find.text('更新失败：超时')).style!.color, tone.slowOnSel);
  });

  /// 成功的一次抓取。
  SubscriptionFetchResult okResult(String url) => SubscriptionFetchResult(
    singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
    name: '订阅A',
    outboundsCount: 0,
    lastUpdated: DateTime(2026, 11, 18).millisecondsSinceEpoch,
    subscribeUrl: url,
    webPageUrl: '',
    isLocalFile: false,
  );

  DioException notFound() {
    final req = RequestOptions(path: 'https://example.com/sub');
    return DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(requestOptions: req, statusCode: 404),
    );
  }

  group('从失败行点「编辑」改好链接以后', () {
    /// 编辑保存要用到的几样东西都放进 get_it（和生产一样）。
    void registerForEdit(SubscriptionItemCubit cubit) {
      sl.registerSingleton<SubscriptionItemCubit>(cubit);
      sl.registerSingleton<SubsCubit>(SubsCubit());
    }

    testWidgets('不是当前订阅也重新抓一次：失败行撤掉，条目里的链接是新的（否则「编辑」是死路）', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      final urls = <String>[];
      // pumpItem 里当前订阅的 id 是 0：这一个不是当前订阅
      final cubit = await pumpItem(
        tester,
        id,
        fetcher: (profile) async {
          urls.add(profile.url);
          if (urls.length == 1) throw notFound();
          return okResult(profile.url);
        },
      );
      registerForEdit(cubit);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('subscription_failure')), findsOneWidget);
      expect(cubit.state.entryOf(id)!.failure, SyncFailure.linkInvalid);

      // 编辑页：改了链接，保存
      final edit = AddSubscriptionCubit()
        ..updateName('订阅A')
        ..updateLink('https://example.com/fixed');
      addTearDown(edit.close);
      await tester.runAsync(() async {
        await edit.updateProfile(profiles.getProfile(id)!, toast: false);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await waitFor(tester, () => cubit.state.entryOf(id)?.syncStatus == SyncStatus.success);
      await tester.pumpAndSettle();

      expect(urls, ['https://example.com/sub', 'https://example.com/fixed']);
      expect(cubit.state.entryOf(id)!.failure, isNull);
      expect(cubit.state.entryOf(id)!.profile!.url, 'https://example.com/fixed');
      expect(find.byKey(const ValueKey('subscription_failure')), findsNothing);
    });

    testWidgets('什么都没改、也没有记着失败的非当前订阅：保存不发请求（和原来一样）', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      var calls = 0;
      final cubit = await pumpItem(
        tester,
        id,
        fetcher: (profile) async {
          calls++;
          return okResult(profile.url);
        },
      );
      registerForEdit(cubit);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      final edit = AddSubscriptionCubit()
        ..updateName('改了名字')
        ..updateLink('https://example.com/sub');
      addTearDown(edit.close);
      await tester.runAsync(() async {
        await edit.updateProfile(profiles.getProfile(id)!);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      expect(calls, 0);
    });

    testWidgets('保存后那一次更新又失败了：从订阅页进的编辑不弹提示条（条目里有那一行）；别处进的照旧弹', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      final cubit = await pumpItem(tester, id, fetcher: (profile) async => throw notFound());
      registerForEdit(cubit);
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();

      Future<void> save({required bool toast, required String link}) async {
        final edit = AddSubscriptionCubit()
          ..updateName('订阅A')
          ..updateLink(link);
        addTearDown(edit.close);
        await tester.runAsync(() async {
          await edit.updateProfile(profiles.getProfile(id)!, toast: toast);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await waitFor(tester, () => cubit.state.entryOf(id)?.syncStatus == SyncStatus.error);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await save(toast: false, link: 'https://example.com/still-bad');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const ValueKey('subscription_failure')), findsOneWidget);

      await save(toast: true, link: 'https://example.com/still-bad-2');
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 6));
    });
  });

  group('失败行的动作去哪里', () {
    /// 条目放在一个最小的路由表里：编辑页和设置页各是一个占位页。
    Future<SubscriptionItemCubit> pumpRouted(WidgetTester tester, int id, Object error) async {
      final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
      addTearDown(vpnBloc.close);
      final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
      addTearDown(profileCubit.close);
      final itemCubit = SubscriptionItemCubit(fetcher: (profile) async => throw error);
      addTearDown(itemCubit.close);
      sl.registerSingleton<ProfileCubit>(profileCubit);
      final router = GoRouter(
        initialLocation: AppRouter.subs,
        routes: [
          GoRoute(
            path: AppRouter.subs,
            builder: (c, s) => Scaffold(
              body: SingleChildScrollView(child: SubscriptionItem(profileId: id, onTap: () {})),
            ),
          ),
          GoRoute(
            path: AppRouter.editSub,
            builder: (c, s) => Scaffold(
              body: Text(
                'edit ${s.pathParameters['id']} quiet=${s.extra == AppRouter.fromSubscriptionsPage} cert=${s.extra == AppRouter.fromSubscriptionsPageCertificate}',
                key: const ValueKey('edit-page'),
              ),
            ),
          ),
          GoRoute(
            path: AppRouter.settings,
            builder: (c, s) => const Scaffold(body: Text('settings', key: ValueKey('settings-page'))),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<ProfileCubit>.value(value: profileCubit),
            BlocProvider<SubscriptionItemCubit>.value(value: itemCubit),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            scaffoldMessengerKey: scaffoldMessengerKey,
            locale: const Locale('zh'),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
      await tester.runAsync(() => itemCubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      return itemCubit;
    }

    testWidgets('「编辑」：打开这个订阅的编辑页，并告诉它是从订阅页来的（保存后的更新失败不再弹提示条）', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      await pumpRouted(tester, id, notFound());
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('edit-page')), findsOneWidget);
      expect(find.text('edit $id quiet=true cert=false'), findsOneWidget);
    });

    testWidgets('「…」里的「编辑订阅」同样告诉编辑页是从订阅页来的', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      await pumpRouted(tester, id, notFound());
      await tester.tap(find.byKey(const ValueKey('subscription_more')));
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byKey(const ValueKey('subscription_more'))));
      await tester.tap(find.text(l10n.editSubscription).last);
      await tester.pumpAndSettle();
      expect(find.text('edit $id quiet=true cert=false'), findsOneWidget);
    });

    testWidgets('「证书设置」：打开这个订阅的编辑页，并告诉它是为证书来的（滚到「允许不安全连接」）', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = profiles.getProfiles().single.id;
      final req = RequestOptions(path: 'https://example.com/sub');
      await pumpRouted(
        tester,
        id,
        DioException(
          requestOptions: req,
          type: DioExceptionType.unknown,
          error: const HandshakeException('CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate'),
        ),
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('edit $id quiet=false cert=true'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-page')), findsNothing);
    });
  });

  testWidgets('「更新全部」几个订阅都失败：各自的条目里留一行，不弹提示条；读屏只听到一句汇总', (tester) async {
    final profiles = await bootstrapDb(tester);
    await tester.runAsync(
      () => profiles.addProfile(
        entry: const ProfileEntry(id: 0, userOrder: 0, name: '订阅B', url: 'https://example.com/b'),
        configJson: kMinimalConfigJson,
      ),
    );
    final ids = profiles.getProfiles().map((e) => e.id).toList();
    expect(ids, hasLength(2));
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
      final map = (message as Map).cast<String, dynamic>();
      if (map['type'] == 'announce') said.add(((map['data'] as Map)['message']) as String);
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));

    final cubit = await pumpItem(tester, ids.first, fetcher: (profile) async => throw TimeoutException('slow'));
    sl.registerSingleton<SubscriptionItemCubit>(cubit);
    final subs = SubsCubit();
    addTearDown(subs.close);
    await waitFor(tester, () => find.text('订阅A').evaluate().isNotEmpty);
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    await tester.runAsync(() async {
      syncAllFromSubscriptionsPage(context, subs, l10n);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitFor(tester, () => ids.every((id) => cubit.state.entryOf(id)?.syncStatus == SyncStatus.error));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const ValueKey('subscription_failure')), findsOneWidget);
    expect(said, [l10n.a11ySyncAllFailed(2)]);
    expect(said.single, '2 个订阅更新失败');
  });

  test('「更新全部」的汇总：全部成功一句，有失败说几个；英文单数、复数都通顺', () async {
    final zh = await S.delegate.load(const Locale('zh'));
    final en = await S.delegate.load(const Locale('en'));
    expect(syncAllSpoken(zh, [true, true]), zh.a11ySyncAllDone);
    expect(syncAllSpoken(zh, [true, false, false]), '2 个订阅更新失败');
    expect(syncAllSpoken(en, [false]), '1 subscription failed to update');
    expect(syncAllSpoken(en, [false, false, true]), '2 subscriptions failed to update');
    // 一个订阅都没有：不说话
    expect(syncAllSpoken(zh, const []), isNull);
  });
}
