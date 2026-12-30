import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 导入时跳过的节点、节点不能跳过时的失败行：订阅条目上怎么说。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final zh = lookupS(const Locale('zh'));

  const skippedA = SkippedOutbound(tag: 'node-a', type: 'shadowsocks', reason: 'unknown method: chacha20-poly1305');
  const skippedB = SkippedOutbound(tag: 'node-b', type: 'vless', reason: 'invalid uuid');

  SubscriptionFetchResult ok(String url, List<SkippedOutbound> skipped) => SubscriptionFetchResult(
    singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
    name: kRowName,
    outboundsCount: 1,
    lastUpdated: 1700000000000,
    subscribeUrl: url,
    webPageUrl: '',
    isLocalFile: false,
    skippedOutbounds: skipped,
  );

  final row = find.byKey(const ValueKey('subscription_skipped'));
  final view = find.byKey(const ValueKey('subscription_skipped_action'));

  testWidgets('更新时跳过了节点：条目里留一行「跳过 N 个配置有错或不支持的节点」和「查看」；下一次没跳过就撤掉', (tester) async {
    var skipped = [skippedA, skippedB];
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, skipped),
    );
    expect(row.hitTestable(), findsNothing);

    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(find.descendant(of: row, matching: find.text(zh.skippedNodesRow(2))), findsOneWidget);
    expect(find.descendant(of: view, matching: find.text(zh.skippedNodesView)), findsOneWidget);
    // 不是失败：没有失败行，字是次要色，不是红的；前面是「过滤掉了」的标志
    expect(find.byKey(const ValueKey('subscription_failure')).hitTestable(), findsNothing);
    final tone = AppTone.of(tester.element(row));
    expect(tester.widget<Text>(find.text(zh.skippedNodesRow(2))).style!.color, tone.mut);
    expect(find.descendant(of: row, matching: find.byIcon(CsIcons.filterList)), findsOneWidget);
    // 「查看」的右边和右上角「…」看得见的圆（宽 28，在 48 的可点范围正中）对齐
    final circle = tester.getCenter(find.byKey(const ValueKey('subscription_more'))).dx + 14;
    expect(tester.getRect(find.byKey(const ValueKey('subscription_skipped_capsule'))).right, closeTo(circle, 0.5));
    // 「查看」可点 48
    expect(tester.getSize(view).height, greaterThanOrEqualTo(48));
    // 读屏先说动作，和失败行的「重试，订阅名」一样
    expect(tester.getSemantics(view).label, '${zh.skippedNodesView}，${zh.skippedNodesTitle}，$kRowName');

    skipped = const [];
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(row.hitTestable(), findsNothing);
  });

  test('跳过的那一行说清是配置的问题：节点连不上不会被跳过', () {
    final en = lookupS(const Locale('en'));
    final hant = lookupS(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
    expect(zh.skippedNodesRow(2), '跳过 2 个配置有错或不支持的节点');
    expect(hant.skippedNodesRow(2), '跳過 2 個設定有錯或不支援的節點');
    expect(en.skippedNodesRow(1), 'Skipped 1 misconfigured or unsupported proxy');
    expect(en.skippedNodesRow(2), 'Skipped 2 misconfigured or unsupported proxies');
    // 面板上还要说：和连不连得上无关，改好以后更新或重新导入就恢复（本地文件更新时读到的可能还是原来那一份）
    expect(zh.skippedNodesNote, allOf(contains('能不能连上无关'), contains('订阅里的配置改好以后，更新或重新导入')));
    expect(hant.skippedNodesNote, allOf(contains('能不能連上無關'), contains('訂閱裡的設定改好以後，更新或重新匯入')));
    expect(en.skippedNodesNote, allOf(contains('not about whether'), contains('update or re-import it')));
  });

  for (final (locale, scale) in [
    (const Locale('zh'), 1.0),
    (const Locale('zh'), 2.0),
    (const Locale('en'), 1.0),
    (const Locale('en'), 2.0),
  ]) {
    testWidgets('360 宽、${locale.languageCode}、字号 $scale 倍：跳过的那一行写得下，不截断；图标在第一行旁边，上下不贴边', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (:cubit, :id) = await pumpSubscriptionRow(
        tester,
        locale: locale,
        fetcher: (profile) async => ok(profile.url, List.filled(128, skippedA)),
      );
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      final text = find.text(lookupS(locale).skippedNodesRow(128));
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse);
      final box = tester.getRect(text);
      final icon = tester.getCenter(find.descendant(of: row, matching: find.byIcon(CsIcons.filterList)));
      expect(icon.dy - box.top, closeTo(17 * scale / 2, 2));
      expect(box.top - tester.getRect(row).top, greaterThanOrEqualTo(4));
      expect(tester.getRect(row).bottom - box.bottom, greaterThanOrEqualTo(4));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('跳过的节点清空后那一行收起：收起的途中仍写上一次的个数，不写「跳过 0 个」', (tester) async {
    var skipped = [skippedA, skippedB];
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, skipped),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    skipped = const [];
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(zh.skippedNodesRow(0)), findsNothing);
    expect(find.text(zh.skippedNodesRow(2)), findsOneWidget);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
  });

  testWidgets('「查看」：从底部升起一块面板，列出每个跳过的节点和导入检查给的原文', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, [skippedA, skippedB]),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();

    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byKey(const ValueKey('skipped-close')), findsNothing, reason: '底部面板往下划就关，不放「关闭」');
    expect(find.text(zh.skippedNodesTitle), findsOneWidget);
    expect(find.text(zh.skippedNodesNote), findsOneWidget);
    expect(find.text('node-a'), findsOneWidget);
    expect(find.text('Shadowsocks · unknown method: chacha20-poly1305'), findsOneWidget);
    expect(find.text('node-b'), findsOneWidget);
    expect(find.text('VLESS · invalid uuid'), findsOneWidget);
  });

  testWidgets('「查看」：原因里提到的节点名同样按界面上的样子写（不画的旗去掉）', (tester) async {
    // 前置节点被跳过时，原因里带着那个节点的名字
    const tw = '\u{1F1F9}\u{1F1FC}';
    const skippedDetour = SkippedOutbound(tag: 'node-e', type: 'vless', reason: 'detour outbound skipped: $tw node-f');
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, [skippedDetour]),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();

    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(find.text('VLESS · detour outbound skipped: node-f'), findsOneWidget);
    expect(find.textContaining(tw), findsNothing);
  });

  testWidgets('矮的屏、英文、字号放大一倍：面板的标题、说明和清单一起滚动，不溢出，最后一个节点也看得到', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 320);
    addTearDown(tester.view.reset);
    final nodes = [
      for (var i = 0; i < 8; i++)
        SkippedOutbound(tag: 'node-$i', type: 'shadowsocks', reason: 'unknown method: chacha20-poly1305'),
    ];
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      locale: const Locale('en'),
      fetcher: (profile) async => ok(profile.url, nodes),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 面板开着时字号放大一倍（横屏、分屏、小窗口里同样矮）
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '面板里的内容溢出了');

    final sheet = find.byType(BottomSheet);
    final last = find.descendant(of: sheet, matching: find.text('node-7'));
    await tester.scrollUntilVisible(
      last,
      40,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Shadowsocks · unknown method: chacha20-poly1305')).hitTestable(), findsWidgets);
    // 面板仍不超过屏高的 0.75
    expect(tester.getSize(sheet).height, lessThanOrEqualTo(320 * 0.75 + 0.5));
  });

  testWidgets('矮的屏、面板有拖动把手、底部有安全区：整块面板（连把手和安全区）不超过屏高的 0.75，最后一个节点也看得到', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 320);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final nodes = [
      for (var i = 0; i < 8; i++)
        SkippedOutbound(tag: 'node-$i', type: 'shadowsocks', reason: 'unknown method: chacha20-poly1305'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        // 和 App 的主题一样，底部面板上面有一条拖动把手
        theme: ThemeData(bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true)),
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => showSkippedNodes(context, nodes), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final sheet = find.byType(BottomSheet);
    expect(tester.getSize(sheet).height, lessThanOrEqualTo(320 * 0.75 + 0.5));
    final last = find.descendant(of: sheet, matching: find.text('node-7'));
    await tester.scrollUntilVisible(
      last,
      40,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
  });

  testWidgets('显示出来名字是空的节点（只有不画的旗）：面板里不留一行空白的标题，只写类型和原因', (tester) async {
    // 两个区域指示符拼成一面显示时不画的旗：T + W
    const hidden = SkippedOutbound(tag: '\u{1F1F9}\u{1F1FC}', type: 'shadowsocks', reason: 'unknown method: x');
    const blank = SkippedOutbound(tag: '  ', type: 'vless', reason: 'invalid uuid');
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, [hidden, blank, skippedB]),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    await tester.tap(view);
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.byWidgetPredicate((w) => w is Text && (w.data ?? '').trim().isEmpty)),
      findsNothing,
    );
    expect(find.descendant(of: sheet, matching: find.text('Shadowsocks · unknown method: x')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('VLESS · invalid uuid')), findsWidgets);
    // 名字不空的照常有标题
    expect(find.descendant(of: sheet, matching: find.text('node-b')), findsOneWidget);
  });

  testWidgets('跳过的那一行和失败行一样高：多出来的是「8 的缝 + 胶囊 32」，块底留白仍是 14', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => ok(profile.url, [skippedA]),
    );
    final item = find.byType(SubscriptionItem);
    final before = tester.getSize(item).height;
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final capsule = find.byKey(const ValueKey('subscription_skipped_capsule'));
    expect(tester.getSize(capsule).height, closeTo(32, 1));
    expect(tester.getRect(item).bottom - tester.getRect(capsule).bottom, closeTo(14, 0.5));
    expect(tester.getSize(item).height - before, closeTo(40, 0.5));
  });

  testWidgets('更新失败但上一次跳过了节点：两行都在，失败行在上；块底留白仍是 14', (tester) async {
    var fail = false;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async {
        if (fail) throw Exception('network down');
        return ok(profile.url, [skippedA]);
      },
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    fail = true;
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final failure = find.byKey(const ValueKey('subscription_failure'));
    expect(find.descendant(of: failure, matching: find.text('更新失败')).hitTestable(), findsOneWidget);
    expect(row.hitTestable(), findsOneWidget);
    expect(tester.getRect(failure).bottom, lessThanOrEqualTo(tester.getRect(row).top + 0.5));
    final capsule = find.byKey(const ValueKey('subscription_skipped_capsule'));
    expect(tester.getRect(find.byType(SubscriptionItem)).bottom - tester.getRect(capsule).bottom, closeTo(14, 0.5));
  });

  testWidgets('更新失败、节点不能跳过：失败行写出是哪个节点，下一步是「重试」', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => throw Exception(
        'Invalid nodes cannot be skipped: route.final references node-b: invalid uuid '
        '(skipped: node-b (vless): invalid uuid)',
      ),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(find.text('更新失败：节点 node-b 配置有错或不支持'), findsOneWidget);
    final action = find.byKey(const ValueKey('subscription_failure_action'));
    expect(find.descendant(of: action, matching: find.text(zh.retry)), findsOneWidget);
    // 读屏的那一句也带节点名
    expect(find.bySemanticsLabel(RegExp('节点 node-b 配置有错或不支持')), findsOneWidget);
  });

  testWidgets('鼠标操作的平台：跳过的那一行同样在订阅这一行下面，「查看」打开的是窗口中间的小面板', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 600);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final (:cubit, :id) = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) async => ok(profile.url, [skippedA]),
      );
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      expect(find.descendant(of: row, matching: find.text(zh.skippedNodesRow(1))), findsOneWidget);
      await tester.tap(view);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('panel-dialog')), findsOneWidget);
      expect(find.text('node-a'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台、节点很多：窗口中间的整块小面板不超过窗口高的 0.75，最后一个节点也看得到', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 600);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final nodes = [
        for (var i = 0; i < 30; i++)
          SkippedOutbound(tag: 'node-$i', type: 'shadowsocks', reason: 'unknown method: chacha20-poly1305'),
      ];
      final (:cubit, :id) = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) async => ok(profile.url, nodes),
      );
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      await tester.tap(view);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final panel = find.byKey(const ValueKey('panel-dialog'));
      expect(tester.getSize(panel).height, lessThanOrEqualTo(600 * 0.75 + 0.5));
      final last = find.descendant(of: panel, matching: find.text('node-29'));
      await tester.scrollUntilVisible(
        last,
        40,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
      // 「关闭」留在面板下面，不跟着清单滚；拿着焦点，点了关掉
      final close = find.byKey(const ValueKey('skipped-close'));
      expect(find.descendant(of: close, matching: find.text('关闭')).hitTestable(), findsOneWidget);
      expect(tester.getRect(close).top, greaterThanOrEqualTo(tester.getRect(last).bottom));
      expect(tester.getRect(panel).bottom - tester.getRect(close).bottom, greaterThanOrEqualTo(16));
      expect(Focus.of(tester.element(find.descendant(of: close, matching: find.text('关闭')))).hasPrimaryFocus, isTrue);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台、窗口最矮、英文、字号放大一倍：面板不溢出，「关闭」在面板里', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 560);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final (:cubit, :id) = await pumpSubscriptionRow(
        tester,
        locale: const Locale('en'),
        fetcher: (profile) async => ok(profile.url, List.filled(8, skippedA)),
      );
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      await tester.tap(view);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byKey(const ValueKey('panel-dialog')));
      final close = tester.getRect(find.byKey(const ValueKey('skipped-close')));
      expect(close.bottom, lessThan(panel.bottom));
      expect(panel.height, lessThanOrEqualTo(560 * 0.75 + 0.5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
