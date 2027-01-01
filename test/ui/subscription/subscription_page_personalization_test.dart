import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/main.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/ui/subscription/mobile/subscription_page_mobile.dart';
import 'package:dio/dio.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 订阅编辑页「覆盖订阅的默认值」区测试（Task 15）：
/// 1. 编辑模式（profileId != null）渲染 UA / 测速 URL / 证书校验三态与
///    「本订阅的附加规则」入口，且编辑值回显；
/// 2. 新建模式不渲染个性化区；
/// 3. 切回「跟随全局」后保存，allowInsecure 列写 NULL 回退全局。
///
/// testWidgets×drift 模式（append_rules_page_test 先例）：库构建/播种经
/// tester.runAsync 于真实事件循环完成，断言用 runAsync + pump 交替驱动。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

void main() {
  // 本文件各用例构建的内存库（tearDown 逐个关闭，避免 drift 并存告警）
  final openedDbs = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    // 保存经过一条全局的串行链（withDownloadPolicy）。每条测试各有一个假时钟：上一条测试
    // 没等完的保存留在链上，换了一条测试以后等不到它，后面的保存会一直挂着。每条测试前清掉，
    // 测试之间就不用讲先后顺序了
    resetDownloadPolicyChain();
    // 读过的资源在 rootBundle 里留着一个 Future，它跟着读它的那条测试的假时钟：换了一条测试以后
    // 再等它，等不到。Windows、Linux 上合并配置要读插件的模板，每条测试前清掉
    rootBundle.clear();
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

  Future<void> pumpPage(
    WidgetTester tester, {
    int? profileId,
    // 给了就用它代替真的下载（保存的结果由测试决定）
    SubscriptionFetch? fetch,
    // 给了就用它代替页面的 cubit（要控制保存走到哪一步时用）
    AddSubscriptionCubit Function()? cubit,
    Locale locale = const Locale('zh'),
    // 从另一页推进来（能返回）；并且是不是为证书来的
    bool pushed = false,
    bool focusCertificate = false,
    // 根部挂的全局设置（设置页的默认 User-Agent 从这里来）。不给就不挂
    GlobalSettingsCubit? globalSettings,
  }) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    // profileId 0 ≠ 待编辑行：编辑保存不触发「选中订阅 sync」网络重抓分支
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());

    final app = MaterialApp(
        // 与生产一致：提示条经全局 key 找 ScaffoldMessenger
        scaffoldMessengerKey: scaffoldMessengerKey,
        // 与生产一致：下载错误经全局 key 找界面语言
        navigatorKey: navigatorKey,
        home: pushed
            ? Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    key: const ValueKey('open-page'),
                    // 和应用里一样：触控的平台是整页，鼠标操作的平台是一块对话框
                    onPressed: () => Navigator.of(context).push(
                      DesktopDialogPage<void>(
                        maxHeight: 680,
                        child: fetch == null && cubit == null
                            ? SubscriptionPage(profileId: profileId, focusCertificate: focusCertificate)
                            : BlocProvider(
                                create: (_) => cubit?.call() ?? AddSubscriptionCubit(fetch: fetch),
                                child: SubscriptionPageMobile(profileId: profileId),
                              ),
                      ).createRoute(context),
                    ),
                    child: const Text('open'),
                  ),
                ),
              )
            : fetch == null && cubit == null
            ? SubscriptionPage(profileId: profileId)
            : BlocProvider(
                create: (_) => cubit?.call() ?? AddSubscriptionCubit(fetch: fetch),
                child: SubscriptionPageMobile(profileId: profileId),
              ),
        // 本文件断言简体中文文案（Task 16 起标签来自 l10n），显式固定
        // locale=zh，避免测试宿主默认 locale（en_US）导致断言漂移；
        // delegates 组合与 main.dart 一致（S + GlobalMaterial 系）
        locale: locale,
        localizationsDelegates: [
          S.delegate,
          // 与 main.dart 同款：material_ui 自带的 GlobalMaterialLocalizations
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
      );
    await tester.pumpWidget(
      globalSettings == null ? app : BlocProvider<GlobalSettingsCubit>.value(value: globalSettings, child: app),
    );
    await tester.pumpAndSettle();
    if (pushed) {
      await tester.tap(find.byKey(const ValueKey('open-page')));
      await tester.pumpAndSettle();
    }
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

  group('鼠标操作的平台上对话框里的左右边线', () {
    final sheet = find.byType(SubscriptionPageMobile);

    /// 一段字画出来的左边（相对对话框）。
    double leftOf(WidgetTester tester, Finder what) => tester.getRect(what).left - tester.getRect(sheet).left;

    void expectBar(WidgetTester tester) {
      final box = tester.getRect(sheet);
      final keys = [
        for (final key in ['cancel-subscription', 'save-subscription']) tester.getRect(find.byKey(ValueKey(key))),
      ]..sort((a, b) => a.right.compareTo(b.right));
      expect(keys.last.right, box.right - 24);
      expect(keys.last.bottom, moreOrLessEquals(box.bottom - 24, epsilon: 0.01));
    }

    /// 输入框：框从 24 起、到右边 24，框里的字再缩进 10，字的样子和别的页一样。
    void expectField(WidgetTester tester, String key) {
      final box = tester.getRect(sheet);
      final field = find.byKey(ValueKey(key));
      final frame = tester.getRect(find.ancestor(of: field, matching: find.byType(FieldFrame)));
      expect(frame.left, box.left + 24, reason: key);
      expect(frame.right, box.right - 24, reason: key);
      expect(frame.height, 36, reason: key);
      final text = find.descendant(of: field, matching: find.byType(EditableText));
      expect(leftOf(tester, text), 34, reason: key);
      expect(tester.getRect(text).center.dy, closeTo(frame.center.dy, 1), reason: '$key：字不在框的中间');
      final tone = AppTone.of(tester.element(field));
      final style = tester.widget<EditableText>(text).style;
      final want = DesktopLook.fieldText(tone);
      expect((style.fontSize, style.fontWeight, style.letterSpacing, style.color), (
        want.fontSize,
        want.fontWeight,
        want.letterSpacing,
        want.color,
      ), reason: key);
    }

    testWidgets('添加：标题、标签、输入框、「选择文件」都从 24 起；说明和框里的字对齐', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(856, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      try {
        await bootstrapDb(tester);
        await pumpPage(tester, pushed: true);
        final box = tester.getRect(sheet);
        expect(leftOf(tester, find.text('添加订阅')), 24);
        expect(tester.getRect(find.text('添加订阅')).top, box.top + 24);
        expect(leftOf(tester, find.text('订阅链接')), 24);
        expect(leftOf(tester, find.text('订阅名称')), 24);
        expectField(tester, 'subscription-link');
        expectField(tester, 'subscription-name');
        expect(leftOf(tester, find.byIcon(CsIcons.folderOpen)), 24);
        expectBar(tester);
        await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'not a link');
        await tester.pumpAndSettle();
        expect(leftOf(tester, find.byKey(const ValueKey('not-a-link'))), 34);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('编辑：「覆盖订阅的默认值」和里面的标签也从 24 起', (tester) async {
      final profiles = await bootstrapDb(tester);
      late int profileId;
      await tester.runAsync(() async {
        profileId = await profiles.addProfile(
          entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
          configJson: '{}',
        );
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(856, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      try {
        await pumpPage(tester, pushed: true, profileId: profileId);
        expect(leftOf(tester, find.text('更新周期')), 24);
        expectField(tester, 'subscription-interval');
        // 没设时写「不自动更新」；填了数，焦点不在这里也看得到单位
        expect(find.descendant(of: find.byKey(const ValueKey('subscription-interval')), matching: find.text('不自动更新')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('subscription-interval')), '1440');
        await tester.showKeyboard(find.byKey(const ValueKey('subscription-name')));
        await tester.pumpAndSettle();
        final unit = find.textContaining('分钟');
        expect(unit, findsOneWidget);
        expect(
          tester.widgetList<AnimatedOpacity>(find.ancestor(of: unit, matching: find.byType(AnimatedOpacity))).map((o) => o.opacity),
          everyElement(1),
        );
        expect(leftOf(tester, find.text('覆盖订阅的默认值')), 24);
        await tester.tap(find.byKey(const ValueKey('subscription-advanced-toggle')));
        await tester.pumpAndSettle();
        expect(leftOf(tester, find.text('User-Agent')), 24);
        expect(leftOf(tester, find.text('允许不安全连接')), 24);
        expect(leftOf(tester, find.byKey(const ValueKey('allow-insecure'))), 24);
        expectBar(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('添加：链接空着时「添加」不能点，回车仍说明原因；填了就能点', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await bootstrapDb(tester);
        await pumpPage(tester, pushed: true);
        DesktopPanelButton add() => tester.widget(find.byKey(const ValueKey('save-subscription')));
        final link = find.byKey(const ValueKey('subscription-link'));
        expect(add().onTap, isNull);
        await tester.showKeyboard(link);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('link-error')), findsOneWidget);
        await tester.enterText(link, '   ');
        await tester.pump();
        expect(add().onTap, isNull);
        await tester.enterText(link, 'https://example.com/sub');
        await tester.pump();
        expect(add().onTap, isNotNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  testWidgets('鼠标操作的平台、这个订阅没有个性化的值：这一节默认收起，只有一行标题；点一下展开，再点收起', (tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: '{}',
      );
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
      expect(toggle, findsOneWidget);
      expect(find.descendant(of: toggle, matching: find.text('覆盖订阅的默认值')), findsOneWidget);
      expect(find.text('User-Agent'), findsNothing);
      expect(find.text('本订阅的附加规则'), findsNothing);
      // 读屏：是一颗按钮，报「已收起」
      expect(
        tester.getSemantics(toggle),
        isSemantics(isButton: true, hasTapAction: true, hasExpandedState: true, isExpanded: false),
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('User-Agent'), findsOneWidget);
      expect(find.text('本订阅的附加规则'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('User-Agent'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台、这个订阅设过个性化的值：这一节默认展开（设过的东西不藏起来）', (tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub', userAgent: 'ProfileUA'),
        configJson: '{}',
      );
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      expect(find.byKey(const ValueKey('subscription-advanced-toggle')), findsOneWidget);
      expect(find.text('ProfileUA'), findsOneWidget);
      // 这一节里的标签和「本订阅的附加规则」那一行用常规字重（和设置页的行名一样）
      FontWeight? weight(String text) => tester
          .renderObject<RenderParagraph>(find.descendant(of: find.text(text), matching: find.byType(RichText), matchRoot: true))
          .text
          .style
          ?.fontWeight;
      expect(weight('User-Agent'), FontWeight.w400);
      expect(weight('允许不安全连接'), FontWeight.w400);
      expect(weight('本订阅的附加规则'), FontWeight.w400);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: find.ancestor(of: find.text('ProfileUA'), matching: find.byType(TextField)), matching: find.byType(EditableText)),
            )
            .style
            .fontWeight,
        FontWeight.w400,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('鼠标操作的平台：对话框和里面的内容一样高', () {
    final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
    Rect panel(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('desktop-dialog-panel')));
    final save = find.byKey(const ValueKey('save-subscription'));

    Future<void> openDialog(WidgetTester tester, {bool editing = false, Size size = const Size(856, 700)}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final profiles = await bootstrapDb(tester);
      int? id;
      if (editing) {
        await tester.runAsync(() async {
          id = await profiles.addProfile(
            entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
            configJson: '{}',
          );
        });
      }
      await pumpPage(tester, profileId: id, pushed: true);
    }

    testWidgets('添加：按钮紧跟在最后一个输入框下面，没有空着的一截', (tester) async {
      await openDialog(tester);
      final name = tester.getRect(find.byKey(const ValueKey('subscription-name')));
      expect(tester.getRect(save).top - name.bottom, inInclusiveRange(8, 40));
      expect(panel(tester).bottom - tester.getRect(save).bottom, inInclusiveRange(8, 24));
      expect(panel(tester).center.dy, closeTo(350, 1));
    }, variant: desktop);

    testWidgets('编辑：展开「覆盖订阅的默认值」时往下长，顶上不动；收起就变回去', (tester) async {
      await openDialog(tester, editing: true, size: const Size(856, 1200));
      final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
      final before = panel(tester);
      expect(tester.getRect(save).top - tester.getRect(toggle).bottom, inInclusiveRange(8, 40));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(panel(tester).top, before.top);
      expect(panel(tester).height, greaterThan(before.height + 80));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(panel(tester), before);
    }, variant: desktop);

    testWidgets('窗口矮得放不下：对话框不出窗口，里面滚动，按钮一直看得到', (tester) async {
      await openDialog(tester, editing: true, size: const Size(520, 420));
      await tester.tap(find.byKey(const ValueKey('subscription-advanced-toggle')));
      await tester.pumpAndSettle();
      expect(panel(tester).top, greaterThanOrEqualTo(24));
      expect(panel(tester).bottom, lessThanOrEqualTo(420 - 24));
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: desktop);

    // 默认窗口里展开以后放不下：滚动条一直在，看得出下面还有（「本订阅的附加规则」在可见区下面）
    testWidgets('编辑、默认窗口、展开以后放不下：滚动条一直看得到', (tester) async {
      await openDialog(tester, editing: true);
      // 表单那一层的滚动条：画出来的滑块有多不透明（0 是看不到）
      double thumb() {
        final bar = find.ancestor(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(Scrollbar));
        final paint = find.descendant(
          of: bar.first,
          matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter),
        );
        return (tester.widget<CustomPaint>(paint.first).foregroundPainter! as ScrollbarPainter).fadeoutOpacityAnimation.value;
      }

      await tester.tap(find.byKey(const ValueKey('subscription-advanced-toggle')));
      await tester.pumpAndSettle();
      final form = find.ancestor(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(form.first).position.maxScrollExtent, greaterThan(0), reason: '这个窗口里应放不下');
      // 停着不动、不悬停：滚动条也画着；Mac 上照系统的设置，默认只在滚动时出现
      await tester.pump(const Duration(seconds: 3));
      expect(thumb(), defaultTargetPlatform == TargetPlatform.macOS ? 0 : 1);
    }, variant: desktop);

    testWidgets('提示条出现在对话框里面、按钮上面', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return call.method == 'Clipboard.getData' ? <String, dynamic>{'text': ''} : null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await openDialog(tester);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      final toast = find.descendant(
        of: find.byKey(const ValueKey('desktop-dialog-panel')),
        matching: find.text(S.of(tester.element(save)).clipboardEmpty),
      );
      expect(toast, findsOneWidget);
      expect(tester.getRect(toast).bottom, lessThanOrEqualTo(tester.getRect(save).top));
      // 提示条那一层不挡着表单
      expect(save.hitTestable(), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 12));
    }, variant: desktop);
  });

  /// 放一条三项个性化都设过的订阅，返回它的编号。
  Future<int> seedPersonalized(WidgetTester tester, ProfileRepository profiles) async {
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'A',
          url: 'https://example.com/sub',
          userAgent: 'ProfileUA',
          testUrl: 'https://example.com/latency',
          allowInsecure: true,
        ),
        configJson: '{}',
      );
    });
    return profileId;
  }

  /// 改名字再保存，等名字落库：保存走完了。个性化那一节里的东西不碰。
  Future<void> renameAndSave(WidgetTester tester, ProfileRepository profiles, int profileId) async {
    await tester.ensureVisible(find.byKey(const ValueKey('subscription-name')));
    await tester.enterText(find.byKey(const ValueKey('subscription-name')), 'B');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-subscription')));
    await waitFor(tester, () => profiles.getProfile(profileId)?.name == 'B');
  }

  testWidgets('更新周期填得太短：红框只围着输入框，高度不变；「至少 15 分钟」写在框的下面，不保存；一改字就撤掉', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    final kept = profiles.getProfile(profileId)?.autoUpdateInterval;
    await pumpPage(tester, profileId: profileId);
    final field = find.byKey(const ValueKey('subscription-interval'));
    final frame = find.ancestor(of: field, matching: find.byType(FieldFrame));
    await tester.ensureVisible(field);
    await tester.enterText(field, '5');
    await tester.pumpAndSettle();
    final before = tester.getSize(frame);
    await tester.tap(find.byKey(const ValueKey('save-subscription')));
    await tester.pumpAndSettle();
    final said = find.text('至少 15 分钟');
    expect(tester.widget<FieldFrame>(frame).error, isTrue);
    expect(tester.getSize(frame), before);
    expect(tester.getRect(said).top, greaterThanOrEqualTo(tester.getRect(frame).bottom + 6));
    expect(profiles.getProfile(profileId)?.autoUpdateInterval, kept);

    await tester.enterText(field, '30');
    await tester.pumpAndSettle();
    expect(tester.widget<FieldFrame>(frame).error, isFalse);
    expect(said.hitTestable(), findsNothing);
  });

  testWidgets('更新周期改对了又改回上次没过的值再保存：读屏不重复播报；不改内容再点一次才再说一遍', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId);
    final field = find.byKey(const ValueKey('subscription-interval'));
    final save = find.byKey(const ValueKey('save-subscription'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '5');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('至少 15 分钟').hitTestable(), findsOneWidget);
    await tester.enterText(field, '15');
    await tester.pumpAndSettle();
    expect(find.text('至少 15 分钟').hitTestable(), findsNothing);
    await tester.enterText(field, '5');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('至少 15 分钟').hitTestable(), findsOneWidget);
    expect(tester.takeAnnouncements(), isEmpty, reason: '那一句收起以后重新出现，由它自己播报，不再手动播报');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), ['至少 15 分钟']);
  });

  testWidgets('没通过校验的那一栏滚到屏幕外面了：点「保存」把它和下面的原因滚回来', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 400);
    addTearDown(tester.view.reset);
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId);
    final field = find.byKey(const ValueKey('subscription-interval'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '5');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('save-subscription'));
    final screen = Rect.fromLTRB(0, 0, 360, tester.getRect(save).top);
    bool shown(Finder finder) => screen.contains(tester.getRect(finder).topLeft) && screen.contains(tester.getRect(finder).bottomLeft);

    for (final towards in [-2000.0, 2000.0]) {
      await tester.drag(find.byType(SingleChildScrollView).first, Offset(0, towards));
      await tester.pumpAndSettle();
      if (towards < 0) expect(shown(field), isFalse, reason: '前提：滚到最下面时这一栏在屏幕外');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(shown(field), isTrue);
      expect(shown(find.text('至少 15 分钟')), isTrue);
    }
  });

  testWidgets('鼠标操作的平台、覆盖订阅的默认值收起着保存：User-Agent、测试 URL、证书校验三项落库的还是原来的值', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      // 设过值的订阅默认展开：先收起
      final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
      expect(find.text('ProfileUA'), findsOneWidget);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('ProfileUA'), findsNothing);
      expect(find.byKey(const ValueKey('allow-insecure')), findsNothing);

      await renameAndSave(tester, profiles, profileId);
      final row = profiles.getProfile(profileId)!;
      expect(row.userAgent, 'ProfileUA', reason: '收起着保存，User-Agent 变了');
      expect(row.testUrl, 'https://example.com/latency', reason: '收起着保存，测试 URL 变了');
      expect(row.allowInsecure, isTrue, reason: '收起着保存，证书校验变了');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台、展开改了三项再收起保存：落库的是改后的值（收起的输入框照样交值）', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      await tester.enterText(find.widgetWithText(TextFormField, 'ProfileUA'), 'EditedUA');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'https://example.com/latency'),
        'https://example.com/edited',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('allow-insecure')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('allow-insecure')), matching: find.text('关闭')));
      await tester.pumpAndSettle();

      final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('EditedUA'), findsNothing);

      await renameAndSave(tester, profiles, profileId);
      final row = profiles.getProfile(profileId)!;
      expect(row.userAgent, 'EditedUA', reason: '收起以后保存，改过的 User-Agent 没有落库');
      expect(row.testUrl, 'https://example.com/edited', reason: '收起以后保存，改过的测试 URL 没有落库');
      expect(row.allowInsecure, isFalse, reason: '收起以后保存，改过的证书校验没有落库');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('手机：测试 URL 填的不是网址：不保存，标签换成要怎么写；改对了照常保存', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId);
    final field = find.widgetWithText(TextFormField, 'https://example.com/latency');
    await tester.ensureVisible(field);
    await tester.enterText(field, 'example.com/latency');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('要以 http:// 或 https:// 开头'), findsOneWidget);
    expect(profiles.getProfile(profileId)!.testUrl, 'https://example.com/latency');

    await tester.enterText(find.widgetWithText(TextFormField, 'example.com/latency'), 'https://example.com/new');
    await tester.pumpAndSettle();
    expect(find.text('要以 http:// 或 https:// 开头'), findsNothing);
    await tester.tap(find.text('保存'));
    await waitFor(tester, () => profiles.getProfile(profileId)?.testUrl == 'https://example.com/new');
  });

  testWidgets('鼠标操作的平台：测试 URL 填错又收起了那一节：保存时展开给人看', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      await tester.enterText(find.widgetWithText(TextFormField, 'https://example.com/latency'), 'example.com');
      final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('example.com'), findsNothing, reason: '前提：收起了');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('example.com'), findsOneWidget);
      expect(find.text('要以 http:// 或 https:// 开头'), findsOneWidget);
      expect(profiles.getProfile(profileId)!.testUrl, 'https://example.com/latency');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('鼠标操作的平台：在更新周期、User-Agent、测试 URL 里按回车就保存', () {
    Future<void> enterAndSubmit(WidgetTester tester, Finder field, String text) async {
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.enterText(field, text);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    testWidgets('更新周期', (tester) async {
      final profiles = await bootstrapDb(tester);
      final profileId = await seedPersonalized(tester, profiles);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpPage(tester, profileId: profileId);
        await enterAndSubmit(tester, find.byKey(const ValueKey('subscription-interval')), '360');
        await waitFor(tester, () => profiles.getProfile(profileId)?.autoUpdateInterval == 360);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('User-Agent', (tester) async {
      final profiles = await bootstrapDb(tester);
      final profileId = await seedPersonalized(tester, profiles);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpPage(tester, profileId: profileId);
        await enterAndSubmit(tester, find.widgetWithText(TextFormField, 'ProfileUA'), 'EditedUA');
        await waitFor(tester, () => profiles.getProfile(profileId)?.userAgent == 'EditedUA');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('测试 URL', (tester) async {
      final profiles = await bootstrapDb(tester);
      final profileId = await seedPersonalized(tester, profiles);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpPage(tester, profileId: profileId);
        await enterAndSubmit(
          tester,
          find.widgetWithText(TextFormField, 'https://example.com/latency'),
          'https://example.com/edited',
        );
        await waitFor(tester, () => profiles.getProfile(profileId)?.testUrl == 'https://example.com/edited');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  testWidgets('鼠标操作的平台：「允许不安全连接」的标签和 User-Agent、测试 URL 的标签一个样式', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPage(tester, profileId: profileId);
      TextStyle styleOf(String text) => tester.widget<Text>(find.text(text)).style!;
      final reference = styleOf('User-Agent');
      expect(styleOf('测试 URL'), reference);
      final cert = styleOf('允许不安全连接');
      expect(cert.fontSize, reference.fontSize);
      expect(cert.fontWeight, reference.fontWeight);
      expect(cert.color, reference.color);
      // 和输入框的标签一样，左边和下面的框对齐
      final certLeft = tester.getRect(find.text('允许不安全连接')).left;
      expect(certLeft, tester.getRect(find.text('User-Agent')).left);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('更新周期能整除成天或小时：后缀里写出换算；除不尽时只写分钟', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId);
    final interval = find.byKey(const ValueKey('subscription-interval'));
    for (final (minutes, shown) in [
      ('1440', '分钟 = 1 天'),
      ('2880', '分钟 = 2 天'),
      ('360', '分钟 = 6 小时'),
      ('90', '分钟'),
    ]) {
      await tester.enterText(interval, minutes);
      await tester.pump();
      expect(find.descendant(of: interval, matching: find.text(shown)), findsOneWidget, reason: '$minutes 分钟');
    }
  });

  testWidgets('更新周期的换算：英文按单复数写', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId, locale: const Locale('en'));
    final interval = find.byKey(const ValueKey('subscription-interval'));
    for (final (minutes, shown) in [
      ('1440', 'minutes = 1 day'),
      ('4320', 'minutes = 3 days'),
      ('60', 'minutes = 1 hour'),
      ('720', 'minutes = 12 hours'),
    ]) {
      await tester.enterText(interval, minutes);
      await tester.pump();
      expect(find.descendant(of: interval, matching: find.text(shown)), findsOneWidget, reason: '$minutes minutes');
    }
  });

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
    expect(find.text('覆盖订阅的默认值'), findsOneWidget);
    expect(find.text('User-Agent'), findsOneWidget);
    // 标签复用全局页的 testUrl 键，措辞统一为「测试 URL」
    expect(find.text('测试 URL'), findsOneWidget);
    expect(find.text('允许不安全连接'), findsOneWidget);
    // 规则入口
    expect(find.text('本订阅的附加规则'), findsOneWidget);

    // 编辑值回显：UA 与测速 URL 文本框内容来自行内定制值
    expect(find.text('ProfileUA'), findsOneWidget);
    expect(find.text('https://p.example/latency'), findsOneWidget);

    // 三态是三块并排（跟随全局 / 开启 / 关闭）：三选项齐备，行内 allowInsecure=true
    // 经 initPersonalization 进 Cubit 状态（选中的是第二块「开启」）
    final allowInsecure = tester.widget<SlideGrid>(
      find.byKey(const ValueKey('allow-insecure')),
    );
    expect(allowInsecure.count, 3);
    expect(allowInsecure.selected, 1);
    final cubitState = tester
        .element(find.text('覆盖订阅的默认值'))
        .read<AddSubscriptionCubit>()
        .state;
    expect(cubitState.allowInsecure, isTrue);

    // 占位文案一个写法：「跟随全局」，后面括号里是现在全局的值。全局未设 UA → 只写「跟随全局」
    //（与单选项文案同串，经 InputDecoration 精确断言）；测速 URL → 括号里是插件默认值
    final uaField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'User-Agent'),
    );
    expect(uaField.decoration?.hintText, '跟随全局');
    final urlField = tester.widget<TextField>(
      find.widgetWithText(TextField, '测试 URL'),
    );
    expect(urlField.decoration?.hintText, '跟随全局（${FlutterSingBoxConstants.defaultTestUrl}）');
  });

  testWidgets('全局设了 User-Agent 和测试 URL：两个占位字都写「跟随全局（现在的全局值）」', (tester) async {
    final profiles = await bootstrapDb(tester);
    SettingsStorage().userAgent = 'ExampleUA/1.0';
    SettingsStorage().testUrl = 'https://example.com/generate_204';
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: '{}',
      );
    });
    await pumpPage(tester, profileId: profileId);
    String? hint(String label) => tester.widget<TextField>(find.widgetWithText(TextField, label)).decoration?.hintText;
    expect(hint('User-Agent'), '跟随全局（ExampleUA/1.0）');
    expect(hint('测试 URL'), '跟随全局（https://example.com/generate_204）');
  });

  // 设置页的 User-Agent 框里显示着默认值：桌面上编辑订阅里的「跟随全局」也带上它，和测试 URL 一个写法
  // 两个「跟随全局」的占位字（User-Agent、测试 URL；桌面上标签在框外，按占位字找）
  Future<List<String?>> followHintsWithDefault(WidgetTester tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: '{}',
      );
    });
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final global = GlobalSettingsCubit(vpnBloc: vpnBloc, defaultUserAgentLoader: () async => 'sing-box/1.0 example');
    addTearDown(global.close);
    await pumpPage(tester, profileId: profileId, globalSettings: global);
    // 桌面上这一节默认收着
    final toggle = find.byKey(const ValueKey('subscription-advanced-toggle'));
    if (toggle.evaluate().isNotEmpty) {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }
    return [
      for (final field in tester.widgetList<TextField>(find.byType(TextField)))
        for (final hint in [
          field.decoration?.hintText,
          if (field.decoration?.hint case final FieldHint hint) hint.text,
        ])
          if (hint?.startsWith('跟随') ?? false) hint,
    ];
  }

  // 桌面的设置页没有「全局设置」这一层，那一组叫「订阅的默认值」：桌面上写「跟随默认值」
  testWidgets('桌面、全局没设 User-Agent：占位字写「跟随默认值（默认 User-Agent）」；证书那一项也写「跟随默认值」', (tester) async {
    expect(await followHintsWithDefault(tester), [
      '跟随默认值（sing-box/1.0 example）',
      '跟随默认值（${FlutterSingBoxConstants.defaultTestUrl}）',
    ]);
    final choice = find.byKey(const ValueKey('allow-insecure'));
    expect(find.descendant(of: choice, matching: find.text('跟随默认值')), findsWidgets);
    expect(find.descendant(of: choice, matching: find.text('跟随全局')), findsNothing);
    expect(tester.widget<SlideGrid>(choice).labelOf!(0), '跟随默认值');
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('手机、全局没设 User-Agent：占位字仍只写「跟随全局」；证书那一项也照旧', (tester) async {
    expect(await followHintsWithDefault(tester), ['跟随全局', '跟随全局（${FlutterSingBoxConstants.defaultTestUrl}）']);
    expect(tester.widget<SlideGrid>(find.byKey(const ValueKey('allow-insecure'))).labelOf!(0), '跟随全局');
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  test('「跟随默认值」三种语言都有', () {
    for (final (locale, plain, withValue) in const [
      (Locale('zh'), '跟随默认值', '跟随默认值（v）'),
      (Locale('en'), 'Follow default', 'Follow default (v)'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '跟隨預設值', '跟隨預設值（v）'),
    ]) {
      final l10n = lookupS(locale);
      expect(l10n.followDefault, plain, reason: '$locale');
      expect(l10n.followDefaultWith('v'), withValue, reason: '$locale');
    }
  });

  test('编辑订阅里这一节和证书那一项，用的是设置页的名字（三种语言）', () {
    for (final locale in const [Locale('zh'), Locale('en'), Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')]) {
      final l10n = lookupS(locale);
      expect(l10n.skipCertificateCheck, l10n.allowInsecure, reason: '$locale');
      // 设置页的组名去掉后面括号里的说明
      final group = l10n.settingsSubscriptionDefaults.split(RegExp(r'（| \(')).first.toLowerCase();
      expect(l10n.subscriptionPersonalizationTitle.toLowerCase(), contains(group), reason: '$locale');
      expect(saveFailedText(l10n, SyncFailure.certificate), contains(l10n.allowInsecure), reason: '$locale');
    }
  });

  testWidgets('编辑时没有「选择文件」（换不了来源，放着一块点不了的键没有用）；添加时有', (tester) async {
    final profiles = await bootstrapDb(tester);
    late int profileId;
    await tester.runAsync(() async {
      profileId = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
        configJson: '{}',
      );
    });
    await pumpPage(tester, profileId: profileId);
    expect(find.text('选择文件'), findsNothing);
    expect(find.text('粘贴'), findsOneWidget);
  });

  testWidgets('添加时有「选择文件」', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, profileId: null);
    expect(find.text('选择文件'), findsOneWidget);
  });

  testWidgets('新建模式不渲染个性化区', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester, profileId: null);

    expect(find.text('覆盖订阅的默认值'), findsNothing);
    expect(find.text('本订阅的附加规则'), findsNothing);
    expect(find.byKey(const ValueKey('allow-insecure')), findsNothing);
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

    // 当前三态选中「开启」（行内 allowInsecure=true），切回「跟随全局」后保存
    final cubit = tester
        .element(find.text('覆盖订阅的默认值'))
        .read<AddSubscriptionCubit>();
    expect(cubit.state.allowInsecure, isTrue);

    // 三块并排：点「跟随全局」那一块（靠下，先滚进可见范围）
    await tester.ensureVisible(find.byKey(const ValueKey('allow-insecure')));
    await tester.pumpAndSettle();
    // 「跟随全局」这四个字也是 UA 输入框的占位文字，所以限定在三块里面找
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('allow-insecure')),
        matching: find.text('跟随全局'),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.allowInsecure, isNull);
    await tester.tap(find.byKey(const ValueKey('save-subscription')));
    await waitFor(
      tester,
      () => profiles.getProfile(profileId)?.allowInsecure == null,
    );

    final row = profiles.getProfile(profileId)!;
    expect(row.allowInsecure, isNull); // 回退全局
    expect(row.userAgent, 'ProfileUA'); // 未动的字段保留
  });

  group('第一次添加订阅', () {
    void mockClipboard(WidgetTester tester, String? text) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return text == null ? null : <String, dynamic>{'text': text};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    }

    testWidgets('添加页有「粘贴」：点了把剪贴板里的链接填进输入框', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, '  https://example.com/sub?token=abc  ');
      await pumpPage(tester);
      expect(find.text('粘贴'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextFormField>(find.byKey(const ValueKey('subscription-link')));
      expect(field.controller!.text, 'https://example.com/sub?token=abc');
      expect(field.controller!.selection.baseOffset, field.controller!.text.length);
    });

    testWidgets('粘贴：复制来的是「链接 + 换行 + 说明文字」时只取链接', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, '\n https://example.com/sub?token=abc\n请复制到客户端使用  ');
      await pumpPage(tester);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byKey(const ValueKey('subscription-link'))).controller!.text,
        'https://example.com/sub?token=abc',
      );
    });

    testWidgets('读剪贴板出错：按「剪贴板里没有内容」处理，不冒出「Unhandled」的报错', (tester) async {
      await bootstrapDb(tester);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') throw PlatformException(code: 'denied');
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpPage(tester);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('剪贴板里没有内容'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    test('添加时的更新周期按链接算：本地文件不自动更新，其余每天一次', () {
      expect(defaultUpdateIntervalFor('https://example.com/sub'), 1440);
      expect(defaultUpdateIntervalFor('  http://example.com/sub  '), 1440);
      expect(defaultUpdateIntervalFor('file:///sdcard/Download/sub.yaml'), isNull);
      expect(defaultUpdateIntervalFor(r'C:\Users\me\sub.yaml'), isNull);
      // 认不出来的按网址算（保存时别处会报错）
      expect(defaultUpdateIntervalFor('不是链接'), 1440);
    });

    testWidgets('添加时保存本地文件：不自动更新（更新周期按链接算，不看那个不在页面上的输入框）', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'file:///no/such/sub.yaml');
      await pumpPage(tester);
      final cubit = tester.element(find.byKey(const ValueKey('subscription-link'))).read<AddSubscriptionCubit>();
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      expect(cubit.state.interval, isNull, reason: '本地文件不自动更新');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      // 这里只看存下来的更新周期，不等保存的结果
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('添加时保存网址：更新周期是每天一次', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://example.com/sub');
      await pumpPage(tester);
      final cubit = tester.element(find.byKey(const ValueKey('subscription-link'))).read<AddSubscriptionCubit>();
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      expect(cubit.state.interval, 1440);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      // 只看存下来的更新周期，不等保存的结果
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('保存失败：原因写在链接输入框下面并留着（红框），不弹提示条；改了链接就撤掉', (tester) async {
      await bootstrapDb(tester);
      // 一个不存在的本地文件：保存一定失败
      mockClipboard(tester, 'file:///no/such/sub.yaml');
      await pumpPage(tester);
      final l10n = S.of(tester.element(find.byKey(const ValueKey('subscription-link'))));
      final line = find.byKey(const ValueKey('save-failure'));
      expect(line, findsNothing);

      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      // 保存在真实的事件循环里读文件：等它失败、那一行出现
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));

      // 仍在这一页；输入框下面有一行「保存失败：文件读不了」
      final text = l10n.saveFailedBecause(l10n.syncFailureFileUnreadable);
      expect(text, '保存失败：文件读不了');
      expect(line, findsOneWidget);
      expect(find.descendant(of: line, matching: find.text(text)), findsOneWidget);
      // 读屏：出现时播报
      expect(tester.getSemantics(line), matchesSemantics(label: text, isLiveRegion: true));
      // 不再弹同一句提示条，更不是英文原文
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      // 链接那一块是红框
      final frame = find.ancestor(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(FieldFrame));
      expect(tester.widget<FieldFrame>(frame).error, isTrue);

      // 过了很久还在（不像提示条几秒就走）
      await tester.pump(const Duration(seconds: 10));
      expect(line, findsOneWidget);

      // 改了链接：这一行撤掉，红框也撤掉
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://example.com/other');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(line, findsNothing);
      expect(tester.widget<FieldFrame>(frame).error, isFalse);
    });

    DioException certError() => DioException(
      requestOptions: RequestOptions(path: 'https://bad-cert.example.com/sub'),
      type: DioExceptionType.unknown,
      error: const HandshakeException('CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate'),
    );

    testWidgets('证书校验没过：那一行是一句完整的话，指向下面的「允许不安全连接」；再保存一次仍失败时这一行不闪；改了链接才撤掉', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://bad-cert.example.com/sub');
      var calls = 0;
      // 第二次保存由测试决定什么时候结束（Completer 要在真实的事件循环里建）
      final second = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) {
          calls++;
          return calls == 1 ? Future.error(certError()) : second.future;
        },
      );
      final l10n = S.of(tester.element(find.byKey(const ValueKey('subscription-link'))));
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: line, matching: find.text(saveFailedText(l10n, SyncFailure.certificate))), findsOneWidget);
      expect(saveFailedText(l10n, SyncFailure.certificate), contains('允许不安全连接'));
      expect(find.byType(SnackBar), findsNothing);
      final height = tester.getSize(line).height;

      // 再保存一次：结果回来之前这一行原样留着（不先收起再展开）
      await tester.tap(find.byKey(const ValueKey('save-subscription')), warnIfMissed: false);
      await tester.pump();
      await waitFor(tester, () => calls == 2);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        expect(line, findsOneWidget);
        expect(tester.getSize(line).height, height, reason: '保存进行中这一行不该收起');
      }
      await tester.runAsync(() async {
        second.completeError(certError());
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await waitFor(tester, () => !tester.element(find.byKey(const ValueKey('subscription-link'))).read<AddSubscriptionCubit>().state.isLoading);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: line, matching: find.text(saveFailedText(l10n, SyncFailure.certificate))), findsOneWidget);
      expect(tester.getSize(line).height, height);
      // 遮罩撤掉时那一句自己播报（liveRegion），不重复
      expect(tester.takeAnnouncements(), isEmpty);

      // 改了链接：撤掉
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://example.com/other');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(line, findsNothing);
    });

    testWidgets('为这个站选了「开启」之后换了链接：选择回到「跟随全局」，不带到另一个站去', (tester) async {
      final profiles = await bootstrapDb(tester);
      mockClipboard(tester, 'https://bad-cert.example.com/sub');
      final seen = <String, bool>{};
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) {
          seen[link.host] = DioClient().allowBadCertificates;
          if (link.host == 'bad-cert.example.com') return Future.error(certError());
          return Future.value(
            SubscriptionFetchResult(
              singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
              name: '订阅B',
              outboundsCount: 0,
              lastUpdated: DateTime(2026, 11, 18).millisecondsSinceEpoch,
              subscribeUrl: link.toString(),
              webPageUrl: '',
              isLocalFile: false,
            ),
          );
        },
      );
      final link = find.byKey(const ValueKey('subscription-link'));
      final l10n = S.of(tester.element(link));
      final choice = find.byKey(const ValueKey('allow-insecure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(choice);
      await tester.tap(find.descendant(of: choice, matching: find.text(l10n.on)));
      await tester.pumpAndSettle();
      final cubit = tester.element(link).read<AddSubscriptionCubit>();
      expect(cubit.state.allowInsecure, isTrue);

      // 只是前后多了空白：还是同一个链接，选择留着
      await tester.enterText(link, ' https://bad-cert.example.com/sub ');
      await tester.pump();
      expect(cubit.state.allowInsecure, isTrue);

      // 换成另一个站：三格还在，回到「跟随全局」
      await tester.enterText(link, 'https://other-site.example.org/sub');
      await tester.pumpAndSettle();
      expect(choice, findsOneWidget);
      expect(cubit.state.allowInsecure, isNull);
      await tester.tap(find.byKey(const ValueKey('save-subscription')), warnIfMissed: false);
      await tester.pump();
      await waitFor(tester, () => profiles.getProfiles().isNotEmpty);
      expect(seen['other-site.example.org'], isFalse, reason: '新的站下载时要校验证书');
      expect(profiles.getProfiles().single.allowInsecure, isNull);
    });

    testWidgets('保存失败的说明下面有「查看解决办法」：打开和这一次失败对应的帮助页', (tester) async {
      final launched = <String>[];
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
        if (call.method == 'launch') launched.add((call.arguments as Map)['url'].toString());
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      final line = find.byKey(const ValueKey('save-failure'));
      final help = find.byKey(const ValueKey('link-note-help'));
      for (final (url, page) in [
        ('https://slow.example.com/sub', 'server-no-response'),
        ('ss://example', 'not-a-subscription-link'),
      ]) {
        await tester.enterText(find.byKey(const ValueKey('subscription-link')), url);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('save-subscription')));
        await tester.pump();
        await waitFor(tester, () => line.evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        expect(tester.getSize(help).height, greaterThanOrEqualTo(48));
        await tester.tap(help);
        await tester.pump();
        expect(launched.last, 'https://clashsing.com/docs/help/$page/', reason: url);
      }
    });

    testWidgets('保存失败占的地方小：说明一行、动作一行，下面的几块只让开 72 以内；两个动作是有底色的胶囊，看得出能点', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://slow.example.com/sub');
      await tester.pumpAndSettle();
      final below = find.byKey(const ValueKey('paste-link'));
      final before = tester.getRect(below).top;
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      final line = find.byKey(const ValueKey('save-failure'));
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(tester.getRect(below).top - before, lessThanOrEqualTo(72));
      for (final (key, icon) in [('link-note-help', CsIcons.openInNew), ('link-note-copy', CsIcons.contentCopy)]) {
        final action = find.byKey(ValueKey(key));
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
        expect(find.descendant(of: action, matching: find.byIcon(icon)), findsOneWidget);
        // 看得见的那一块：和「粘贴」那一块同一种底色，不压着说明，也不挨着下面的按钮
        final body = find.descendant(
          of: action,
          matching: find.byWidgetPredicate((w) => w is Container && w.decoration is ShapeDecoration),
        );
        expect((tester.widget<Container>(body).decoration! as ShapeDecoration).color, AppTone.of(tester.element(body)).card);
        expect(tester.getSize(body).height, 32);
        expect(tester.getRect(body).top, greaterThanOrEqualTo(tester.getRect(line).bottom + 4));
        expect(tester.getRect(below).top, greaterThanOrEqualTo(tester.getRect(body).bottom + 8));
      }
    });

    testWidgets('屏窄、字长，两颗胶囊一行放不下时先去掉图标，仍是一行', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(260, 640);
      addTearDown(tester.view.reset);
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      final help = find.byKey(const ValueKey('link-note-help'));
      final copy = find.byKey(const ValueKey('link-note-copy'));
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://slow.example.com/sub');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => help.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(tester.getCenter(copy).dy, tester.getCenter(help).dy);
      expect(find.descendant(of: help, matching: find.byType(Icon)), findsNothing);
      expect(find.descendant(of: copy, matching: find.byType(Icon)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('手打链接后保存失败：键盘收起，输入框的焦点还在；再点输入框，键盘又出来', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      final field = find.byKey(const ValueKey('subscription-link'));
      await tester.enterText(field, 'https://slow.example.com/sub');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      final line = find.byKey(const ValueKey('save-failure'));
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
      await tester.tap(field);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue, reason: '再点输入框，键盘应当出来');
    });

    testWidgets('系统字号 2 倍：胶囊长高、折成两行，和说明、彼此、下面的按钮之间都还有空隙', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://slow.example.com/sub');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      final line = find.byKey(const ValueKey('save-failure'));
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      Rect body(String key) => tester.getRect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byWidgetPredicate((w) => w is Container && w.decoration is ShapeDecoration),
        ),
      );
      final help = body('link-note-help');
      final copy = body('link-note-copy');
      expect(help.top - tester.getRect(line).bottom, greaterThanOrEqualTo(8));
      expect(copy.top - help.bottom, greaterThanOrEqualTo(8));
      expect(tester.getRect(find.byKey(const ValueKey('paste-link'))).top - copy.bottom, greaterThanOrEqualTo(8));
    });

    testWidgets('原因不明的保存失败：页面写着报错原文，「复制问题」只写「保存失败」', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(StateError('odd detail secret')),
      );
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://example.com/sub');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.textContaining('odd detail secret'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('link-note-copy')));
      await tester.pump();
      expect(copied.single, contains('写着「保存失败」'));
      expect(copied.single, isNot(contains('secret')));
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    for (final (locale, said) in [
      (const Locale('zh'), '写着「保存失败：订阅下载失败，请稍后重试」'),
      (const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '写着「儲存失敗：訂閱下載失敗，請稍後重試」'),
      (const Locale('en'), "it says “Couldn’t save: Failed to download the subscription. Try again later”"),
    ]) {
      testWidgets('链接里没有主机名、下载时才失败：「复制问题」照抄页面上的整句，不带填的内容（$locale）', (tester) async {
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
          return null;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
        await bootstrapDb(tester);
        await pumpPage(
          tester,
          locale: locale,
          // 没有主机名的地址，网络库在发出请求之前就这样报错
          fetch: ({required link, name, userAgent}) => Future.error(
            DioException(
              requestOptions: RequestOptions(path: '$link'),
              error: ArgumentError('No host specified in URI $link'),
            ),
          ),
        );
        await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https:///abc-pasted');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('save-subscription')));
        await tester.pump();
        await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('link-note-copy')));
        await tester.pump();
        expect(copied.single, allOf(contains(said), contains('/docs/help/subscription-failed/')));
        expect(copied.single, isNot(contains('abc-pasted')));
        await tester.pumpAndSettle(const Duration(seconds: 8));
      });
    }

    testWidgets('不是证书问题的失败（超时）：不给「允许不安全连接」', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://slow.example.com/sub');
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(requestOptions: RequestOptions(path: link.toString()), type: DioExceptionType.connectionTimeout),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('allow-insecure')), findsNothing);
    });

    testWidgets('添加时证书校验没过：就地展开这个订阅的「允许不安全连接」；选「开启」再保存，这一次下载不校验证书，选择存进这个订阅', (tester) async {
      final profiles = await bootstrapDb(tester);
      mockClipboard(tester, 'https://bad-cert.example.com/sub');
      final seen = <bool>[];
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) {
          seen.add(DioClient().allowBadCertificates);
          if (!DioClient().allowBadCertificates) return Future.error(certError());
          return Future.value(
            SubscriptionFetchResult(
              singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
              name: '订阅A',
              outboundsCount: 0,
              lastUpdated: DateTime(2026, 11, 18).millisecondsSinceEpoch,
              subscribeUrl: link.toString(),
              webPageUrl: '',
              isLocalFile: false,
            ),
          );
        },
      );
      final l10n = S.of(tester.element(find.byKey(const ValueKey('subscription-link'))));
      final choice = find.byKey(const ValueKey('allow-insecure'));
      expect(choice, findsNothing);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      // 那一句指向下面的三格（和设置页同一个名字），不再让人去开全局开关
      expect(saveFailedText(l10n, SyncFailure.certificate), contains('下面的「允许不安全连接」'));
      expect(choice, findsOneWidget);
      expect(SettingsStorage().allowInsecureConnections, isFalse);
      await tester.ensureVisible(choice);
      await tester.tap(find.descendant(of: choice, matching: find.text(l10n.on)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')), warnIfMissed: false);
      await tester.pump();
      await waitFor(tester, () => profiles.getProfiles().isNotEmpty);
      expect(seen, [false, true]);
      expect(profiles.getProfiles().single.allowInsecure, isTrue);
      // 全局开关没被动过；这一次下载结束后也恢复了
      expect(SettingsStorage().allowInsecureConnections, isFalse);
      expect(DioClient().allowBadCertificates, isFalse);
    });

    testWidgets('下载还没回来时把链接改了，旧链接随后失败：这个失败不写在新链接下面，新链接不标红', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://old.example.com/sub');
      final pending = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      await pumpPage(tester, fetch: ({required link, name, userAgent}) => pending.future);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://new.example.com/sub');
      await tester.pump();
      await tester.runAsync(() async {
        pending.completeError(certError());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('save-failure')), findsNothing);
      expect(find.byKey(const ValueKey('allow-insecure')), findsNothing);
    });

    testWidgets('原因不明的保存失败：没有别的线索，带上原文的第一行', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://example.com/sub');
      await pumpPage(tester, fetch: ({required link, name, userAgent}) async => throw StateError('disk full'));
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: line, matching: find.text('保存失败：Bad state: disk full')), findsOneWidget);
    });

    testWidgets('节点不能用、配置离不开它：写出是哪个节点，不是截断的英文原文', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://example.com/sub');
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) async => throw Exception(
          'Invalid nodes cannot be skipped: route.final references node-b: invalid uuid '
          '(skipped: node-b (vless): invalid uuid)',
        ),
      );
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.descendant(of: line, matching: find.text('保存失败：节点 node-b 配置有错或不支持，请联系服务商')),
        findsOneWidget,
      );
    });

    testWidgets('订阅里一个能用的节点都没有：写「订阅里没有能用的节点」，不是「内容不是订阅」', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://example.com/sub');
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) async => throw Exception(
          'Invalid nodes cannot be skipped: no usable proxy outbound left (skipped: node-a (shadowsocks): unknown method: x)',
        ),
      );
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: line, matching: find.text('保存失败：订阅里没有能用的节点，请联系服务商')), findsOneWidget);
    });

    testWidgets('英文界面、320 宽：证书那一句折成几行，不溢出', (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await bootstrapDb(tester);
      mockClipboard(tester, 'https://bad-cert.example.com/sub');
      await pumpPage(
        tester,
        locale: const Locale('en'),
        fetch: ({required link, name, userAgent}) async => throw certError(),
      );
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      final l10n = S.of(tester.element(line));
      expect(find.descendant(of: line, matching: find.text(saveFailedText(l10n, SyncFailure.certificate))), findsOneWidget);
      expect(saveFailedText(l10n, SyncFailure.certificate), isNot(contains(', You')));
      // 在屏幕宽度以内
      expect(tester.getRect(line).right, lessThanOrEqualTo(320));
    });

    testWidgets('以前存下的链接没有 https://：编辑时没动链接，照样能保存；改成另一个不对的才拦', (tester) async {
      final profiles = await bootstrapDb(tester);
      late final int id;
      await tester.runAsync(() async {
        id = await profiles.addProfile(
          entry: const ProfileEntry(id: 0, userOrder: 0, name: '订阅A', url: 'example.com/sub'),
          configJson: '{"dns":{},"inbounds":[],"outbounds":[{"type":"direct","tag":"direct"}],"route":{}}',
        );
      });
      await pumpPage(tester, profileId: id);
      String? name() => profiles.getProfiles().single.name;
      final save = find.byKey(const ValueKey('save-subscription'));

      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'example.com/other');
      await tester.enterText(find.widgetWithText(TextField, '订阅A'), '订阅B');
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接，要以 http:// 或 https:// 开头'), findsOneWidget);
      expect(name(), '订阅A');

      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'example.com/sub');
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();
      await waitFor(tester, () => name() == '订阅B');
      expect(name(), '订阅B');
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('编辑时保存失败（写库出错，和链接无关）：写那一行，但不把链接输入框标红', (tester) async {
      final profiles = await bootstrapDb(tester);
      late final int id;
      await tester.runAsync(() async {
        id = await profiles.addProfile(
          entry: const ProfileEntry(id: 0, userOrder: 0, name: '订阅A', url: 'https://example.com/sub'),
          configJson: '{"dns":{},"inbounds":[],"outbounds":[{"type":"direct","tag":"direct"}],"route":{}}',
        );
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 480);
      addTearDown(tester.view.reset);
      await pumpPage(tester, profileId: id);
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      // 保存时要用到的订阅列表状态没有登记：updateProfile 落库以后会抛错，走页面的兜底
      final line = find.byKey(const ValueKey('save-failure'));
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => line.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(line, findsOneWidget);
      // 滚到了下面才点「保存」：那一行在上面，滚回来看得见
      await tester.pump(const Duration(milliseconds: 500));
      expect(line.hitTestable(), findsOneWidget);
      // 帮助页没有写这种失败
      expect(find.byKey(const ValueKey('link-note-help')), findsNothing);
      final frame = find.ancestor(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(FieldFrame));
      expect(tester.widget<FieldFrame>(frame).error, isFalse);
    });

    testWidgets('剪贴板是空的：说一句「剪贴板里没有内容」，输入框不动', (tester) async {
      await bootstrapDb(tester);
      mockClipboard(tester, null);
      await pumpPage(tester);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('剪贴板里没有内容'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('subscription-link'))).controller!.text, isEmpty);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('输入框：聚焦时是整块一圈的框（圆角跟这一块走），输入框自己不画线', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      final link = find.byKey(const ValueKey('subscription-link'));
      final field = find.descendant(of: link, matching: find.byType(TextField));
      final d = tester.widget<TextField>(field).decoration!;
      for (final b in [d.border, d.enabledBorder, d.focusedBorder, d.errorBorder, d.focusedErrorBorder, d.disabledBorder]) {
        expect(b!.borderSide, BorderSide.none, reason: '$b 画了线');
      }
      final frame = find.ancestor(of: link, matching: find.byType(FieldFrame));
      expect(frame, findsOneWidget);
      // 这一组的第一块：上面大圆角，下面小圆角
      expect(
        tester.widget<FieldFrame>(frame).radius,
        const BorderRadius.vertical(top: Radius.circular(Tiles.outer), bottom: Radius.circular(Tiles.inner)),
      );
      // 页面上每一个输入框都包着
      expect(find.byType(FieldFrame), findsNWidgets(find.byType(TextField).evaluate().length));

      // 空着保存：链接不合规，是红框
      expect(tester.widget<FieldFrame>(frame).error, isFalse);
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(tester.widget<FieldFrame>(frame).error, isTrue);
      await tester.pumpAndSettle();
    });

    testWidgets('添加时不露出「更新周期」（用默认值）', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      expect(find.text('更新周期'), findsNothing);
      expect(find.byKey(const ValueKey('subscription-interval')), findsNothing);
    });

    testWidgets('编辑时有「更新周期」', (tester) async {
      final profiles = await bootstrapDb(tester);
      late int id;
      await tester.runAsync(() async {
        await profiles.addProfile(
          entry: const ProfileEntry(id: 0, userOrder: 0, name: '订阅A', url: 'https://example.com/sub', autoUpdateInterval: 1440),
          configJson: '{"dns":{},"inbounds":[],"outbounds":[],"route":{}}',
        );
        id = profiles.getProfiles().single.id;
      });
      await pumpPage(tester, profileId: id);
      expect(find.byKey(const ValueKey('subscription-interval')), findsOneWidget);
    });

    testWidgets('340 宽的屏上三块（选择文件、扫描二维码、粘贴）都放得下：字最多缩到八五成，不会小得看不清', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 700);
      addTearDown(tester.view.reset);
      await bootstrapDb(tester);
      await pumpPage(tester);
      for (final label in ['选择文件', '粘贴']) {
        // 字在 FittedBox 里：画出来的高度除以排版的高度就是缩小的比例
        final box = tester.renderObject<RenderBox>(find.text(label));
        final painted = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
        final scale = painted.height / box.size.height;
        expect(scale, greaterThanOrEqualTo(0.85 - 0.001), reason: '$label 缩到了 $scale');
        expect(scale, lessThanOrEqualTo(1.0001), reason: label);
        // 整块在屏幕里
        expect(painted.left, greaterThanOrEqualTo(0));
        expect(painted.right, lessThanOrEqualTo(340));
      }
    });
  });

  group('第一档', () {
    Future<int> addProfile(WidgetTester tester, ProfileRepository profiles) async {
      late int id;
      await tester.runAsync(() async {
        id = await profiles.addProfile(
          entry: const ProfileEntry(id: 0, userOrder: 0, name: '订阅A', url: 'https://example.com/sub', autoUpdateInterval: 1440),
          configJson: '{"dns":{},"inbounds":[],"outbounds":[],"route":{}}',
        );
      });
      return id;
    }

    final link = find.byKey(const ValueKey('subscription-link'));
    final note = find.byKey(const ValueKey('not-a-link'));

    testWidgets('「粘贴」带图标（content_paste）；链接输入框的占位字是「粘贴订阅链接」', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      final paste = find.byKey(const ValueKey('paste-link'));
      expect(find.descendant(of: paste, matching: find.byIcon(CsIcons.contentPaste)), findsOneWidget);
      expect(find.text('粘贴订阅链接'), findsOneWidget);
      expect(find.textContaining('http(s)://'), findsNothing);
    });

    testWidgets('填的内容明显不是链接：输入框下面写「这不像订阅链接」；改对就撤掉；空的不写；点「保存」不去下载', (tester) async {
      await bootstrapDb(tester);
      var calls = 0;
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) {
          calls++;
          return Future.error(const FormatException('x'));
        },
      );
      expect(note, findsNothing);

      await tester.enterText(link, '你的订阅已复制');
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      expect(find.descendant(of: note, matching: find.text('这不像订阅链接')), findsOneWidget);
      // 和「保存失败」那一行同一种字：12 号、加粗、红
      final style = tester.widget<Text>(find.descendant(of: note, matching: find.byType(Text))).style!;
      expect((style.fontSize, style.fontWeight), (12, FontWeight.w700));
      // 靠左，和输入框里的字对齐
      // 靠左：和输入框的字同一条左边（测试窗口比 600 宽时页面内容居中，所以按输入框量）
      final fieldLeft = tester.getTopLeft(find.byType(TextField).first).dx;
      expect(tester.getTopLeft(find.descendant(of: note, matching: find.byType(Text))).dx - fieldLeft, lessThan(40));

      // 正在敲「htt…」：不提醒
      await tester.enterText(link, 'htt');
      await tester.pumpAndSettle();
      expect(note, findsNothing);
      await tester.enterText(link, 'https://example.com/sub');
      await tester.pumpAndSettle();
      expect(note, findsNothing);
      await tester.enterText(link, '');
      await tester.pumpAndSettle();
      expect(note, findsNothing);

      // 下载一定失败，不去下载：换成说清楚要怎么开头的一句，提醒的那一句不再出现
      await tester.enterText(link, 'example.com/sub');
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byKey(const ValueKey('save-failure')), findsNothing);
      expect(find.descendant(of: note, matching: find.text('这不像订阅链接，要以 http:// 或 https:// 开头')), findsOneWidget);
      expect(find.text('这不像订阅链接'), findsNothing);
    });

    testWidgets('提醒收起的途中：那一行还是「这不像订阅链接」，标识不换成保存失败的', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      await tester.enterText(link, '你的订阅已复制');
      await tester.pumpAndSettle();
      await tester.enterText(link, 'https://example.com/sub');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      // 还在收：字没换，标识也不该换
      expect(find.text('这不像订阅链接'), findsOneWidget);
      expect(note, findsOneWidget);
      expect(find.byKey(const ValueKey('save-failure')), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接'), findsNothing);
    });

    testWidgets('Windows 盘符路径、UNC 路径不提醒（保存时按本地文件处理）', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      for (final path in [r'C:\Users\a\sub.yaml', 'D:/subs/a.yaml', r'\\nas\share\a.yaml']) {
        await tester.enterText(link, path);
        await tester.pumpAndSettle();
        expect(note, findsNothing, reason: path);
      }
    });

    /// 添加时点保存，下载停在 [pending] 上；返回下载被调了几次。
    Future<int Function()> startPendingSave(WidgetTester tester, Completer<SubscriptionFetchResult> pending) async {
      var calls = 0;
      await pumpPage(
        tester,
        pushed: true,
        fetch: ({required link, name, userAgent}) {
          calls++;
          return pending.future;
        },
      );
      await tester.enterText(link, 'https://example.com/new');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => calls == 1);
      return () => calls;
    }

    /// 取消以后的样子：不转圈，留在这一页，链接还在，什么都不写；迟到的结果回来也不写库。
    Future<void> expectCancelled(
      WidgetTester tester,
      ProfileRepository profiles,
      Completer<SubscriptionFetchResult> pending,
    ) async {
      // 撤掉的那一行有收起的动画：等它收完
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SubscriptionPageMobile), findsOneWidget);
      expect(find.text('https://example.com/new'), findsOneWidget);
      expect(find.text('正在保存'), findsNothing);
      expect(find.byKey(const ValueKey('save-failure')), findsNothing);
      // 下载迟到回来：成功也不写库，页面不关
      await tester.runAsync(() async {
        pending.complete(
          SubscriptionFetchResult(
            singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
            name: '示例订阅',
            outboundsCount: 0,
            lastUpdated: 0,
            subscribeUrl: 'https://example.com/new',
            webPageUrl: '',
            isLocalFile: false,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(profiles.getProfiles(), isEmpty);
      expect(find.byType(SubscriptionPageMobile), findsOneWidget);
      expect(find.byKey(const ValueKey('save-failure')), findsNothing);
    }

    testWidgets('添加时保存进行中按系统返回：取消这次保存，留在这一页，链接保留；再按返回才问「放弃添加？」', (tester) async {
      final profiles = await bootstrapDb(tester);
      final pending = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      await startPendingSave(tester, pending);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('放弃添加？'), findsNothing);
      await expectCancelled(tester, profiles, pending);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃添加？'), findsOneWidget);
      expect(find.text('填的内容会丢失。'), findsOneWidget);
    });

    testWidgets('添加时保存进行中点转圈下面的「取消」：和按返回一样，并撤掉上一次的失败', (tester) async {
      final profiles = await bootstrapDb(tester);
      // 第一次保存失败，留下一行红字
      final failing = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      final pending = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      var calls = 0;
      await pumpPage(
        tester,
        pushed: true,
        fetch: ({required link, name, userAgent}) {
          calls++;
          return calls == 1 ? failing.future : pending.future;
        },
      );
      await tester.enterText(link, 'https://example.com/new');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => calls == 1);
      await tester.runAsync(() async {
        failing.completeError(const FormatException('x'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      // 再保存一次，这次停住，点「取消」
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => calls == 2);
      await tester.tap(find.byKey(const ValueKey('cancel-save')));
      await tester.pump();
      await expectCancelled(tester, profiles, pending);
    });

    testWidgets('鼠标操作的平台：保存进行中只看得到转圈下面的那一颗「取消」，右下角的「添加」不挪位置', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await bootstrapDb(tester);
        final pending = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
        await pumpPage(tester, pushed: true, fetch: ({required link, name, userAgent}) => pending.future);
        const below = ValueKey('cancel-subscription'), save = ValueKey('save-subscription');
        await tester.enterText(link, 'https://example.com/new');
        await tester.pump();
        expect(find.byKey(below), isNot(paintsNothing));
        final place = tester.getRect(find.byKey(save));
        await tester.tap(find.byKey(save));
        await tester.pump();
        expect(find.byKey(const ValueKey('cancel-save')), findsOneWidget);
        expect(find.byKey(below), paintsNothing);
        expect(tester.getRect(find.byKey(save)), place);
        for (var i = 0; i < 10; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(
            find.ancestor(of: find.byElementPredicate((e) => e == primaryFocus?.context), matching: find.byKey(below)),
            findsNothing,
            reason: '键盘走到了看不见的「取消」上',
          );
        }
        await tester.tap(find.byKey(const ValueKey('cancel-save')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(below), isNot(paintsNothing));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('添加时下载已经回来、正在写库：按返回取消不了，照旧说「正在保存」，转圈留着', (tester) async {
      await bootstrapDb(tester);
      final done = (await tester.runAsync(() async => Completer<SaveResult>()))!;
      await pumpPage(tester, pushed: true, cubit: () => _CommittedSaveCubit(done));
      await tester.enterText(link, 'https://example.com/new');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('正在保存'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(SubscriptionPageMobile), findsOneWidget);
      // 保存完成：关页
      await tester.runAsync(() async {
        done.complete(SaveResult(isSuccess: true));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionPageMobile), findsNothing);
    });

    testWidgets('编辑时保存进行中按系统返回：不问「放弃修改？」，说「正在保存」，留在这一页等结果', (tester) async {
      final profiles = await bootstrapDb(tester);
      late int profileId;
      await tester.runAsync(() async {
        profileId = await profiles.addProfile(
          entry: ProfileEntry(id: 0, userOrder: 0, name: 'A', url: 'https://example.com/sub'),
          configJson: '{}',
        );
      });
      await pumpPage(tester, profileId: profileId, pushed: true);
      await tester.enterText(find.byKey(const ValueKey('subscription-name')), 'B');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('放弃修改？'), findsNothing);
      expect(find.text('正在保存'), findsOneWidget);
      expect(find.byType(SubscriptionPageMobile), findsOneWidget);
      await waitFor(tester, () => profiles.getProfile(profileId)?.name == 'B');
      await tester.pumpAndSettle();
    });

    testWidgets('添加时服务器回 404：链接下面写出状态码和下一步', (tester) async {
      await bootstrapDb(tester);
      final options = RequestOptions(path: 'https://example.com/gone');
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response<dynamic>(requestOptions: options, statusCode: 404),
          ),
        ),
      );
      await tester.enterText(link, 'https://example.com/gone');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('链接找不到（404），到服务商那里重新复制'), findsOneWidget);
    });

    testWidgets('添加本地文件、内容读不懂：仍写「内容不是订阅」（本地文件没有服务商可找）', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        fetch: ({required link, name, userAgent}) => Future.error(const FormatException('x')),
      );
      await tester.enterText(link, 'file:///sdcard/Download/sub.yaml');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => find.byKey(const ValueKey('save-failure')).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('保存失败：内容不是订阅'), findsOneWidget);
      // 帮助页没有写这种失败
      expect(find.byKey(const ValueKey('link-note-help')), findsNothing);
    });

    testWidgets('添加时只敲了空白：不算填了东西，返回不问', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester, pushed: true);
      await tester.enterText(link, '   ');
      await tester.enterText(find.byKey(const ValueKey('subscription-name')), '  ');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsNothing);
      expect(find.byType(SubscriptionPageMobile), findsNothing);
    });

    testWidgets('没有修改：点返回直接回去，不问', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = await addProfile(tester, profiles);
      await pumpPage(tester, profileId: id, pushed: true);
      await tester.tap(find.byIcon(CsIcons.arrowBack));
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsNothing);
      expect(find.byType(SubscriptionPageMobile), findsNothing);
    });

    testWidgets('编辑时改了没保存：点返回先问「放弃修改？」；「继续编辑」留在这一页，「放弃」才回去', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = await addProfile(tester, profiles);
      await pumpPage(tester, profileId: id, pushed: true);
      await tester.enterText(link, 'https://example.com/changed');
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CsIcons.arrowBack));
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsOneWidget);
      expect(find.text('还没保存的修改会丢失。'), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionPageMobile), findsOneWidget);
      expect(tester.widget<TextFormField>(link).controller!.text, 'https://example.com/changed');

      // 系统返回（手势、返回键）走同一条路
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsOneWidget);
      await tester.tap(find.text('放弃'));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionPageMobile), findsNothing);
      // 没有写库
      expect(profiles.getProfiles().single.url, 'https://example.com/sub');
    });

    testWidgets('只改了「允许不安全连接」也算有修改', (tester) async {
      final profiles = await bootstrapDb(tester);
      final id = await addProfile(tester, profiles);
      await pumpPage(tester, profileId: id, pushed: true);
      await tester.ensureVisible(find.byKey(const ValueKey('allow-insecure')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('allow-insecure')), matching: find.text('开启')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsOneWidget);
    });

    testWidgets('添加时填了链接没保存：返回也先问；什么都没填直接回去', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester, pushed: true);
      await tester.enterText(link, 'https://example.com/new');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃添加？'), findsOneWidget);
      await tester.tap(find.text('放弃'));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionPageMobile), findsNothing);

      await tester.tap(find.byKey(const ValueKey('open-page')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃添加？'), findsNothing);
      expect(find.byType(SubscriptionPageMobile), findsNothing);
    });

    testWidgets('平常打开编辑页：停在最上面，「允许不安全连接」那一节在画面下面', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 560);
      addTearDown(tester.view.reset);
      final profiles = await bootstrapDb(tester);
      final id = await addProfile(tester, profiles);
      await pumpPage(tester, profileId: id, pushed: true);
      final grid = find.byKey(const ValueKey('allow-insecure'));
      // 平常：这一节在屏幕下面，看不到
      expect(tester.getTopLeft(grid).dy, greaterThan(560 - 140));
    });

    testWidgets('为证书来的：打开后「允许不安全连接」那一节整个在画面里；滚过去不算修改', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 560);
      addTearDown(tester.view.reset);
      final profiles = await bootstrapDb(tester);
      final id = await addProfile(tester, profiles);
      await pumpPage(tester, profileId: id, pushed: true, focusCertificate: true);
      final grid = find.byKey(const ValueKey('allow-insecure'));
      final top = tester.getTopLeft(grid).dy, bottom = tester.getBottomLeft(grid).dy;
      expect(top, greaterThan(0));
      // 整节在保存按钮上面
      expect(bottom, lessThan(tester.getTopLeft(find.byKey(const ValueKey('save-subscription'))).dy));
      // 滚过去不算修改：返回不问
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsNothing);
    });
  });

  testWidgets('手机上输入框里的字离左边 18，和下面的拼块一样', (tester) async {
    final profiles = await bootstrapDb(tester);
    final profileId = await seedPersonalized(tester, profiles);
    await pumpPage(tester, profileId: profileId);
    final field = find.byKey(const ValueKey('subscription-interval'));
    final frame = tester.getRect(find.ancestor(of: field, matching: find.byType(FieldFrame)));
    expect(tester.getRect(find.descendant(of: field, matching: find.byType(EditableText))).left - frame.left, 18);
  });
}

/// 下载已经回来、正在写库的那一段：保存停在 [done] 上，取消不起作用。
class _CommittedSaveCubit extends AddSubscriptionCubit {
  _CommittedSaveCubit(this.done);

  final Completer<SaveResult> done;

  @override
  Future<SaveResult> saveSubscription() {
    emit(state.copyWith(isLoading: true));
    return done.future.whenComplete(() => emit(state.copyWith(isLoading: false)));
  }

  @override
  bool cancelSave() => false;
}
