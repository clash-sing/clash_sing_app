import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/subscription_row_harness.dart';

/// 库里有这条订阅、配置文件却不在（例如重装时配置文件被删了、数据库留着）：
/// 订阅页里照样有这一项，能更新、能删；更新成功后恢复成平常的样子。
void main() {
  const name = '示例订阅';
  const note = '配置文件读不到，更新后可用';
  final entry = ProfileEntry(id: 0, userOrder: 0, name: name, url: 'https://example.com/sub');

  SubscriptionFetchResult ok(String url) => SubscriptionFetchResult(
    singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
    name: name,
    outboundsCount: 1,
    lastUpdated: 1700000000000,
    subscribeUrl: url,
    webPageUrl: '',
    isLocalFile: false,
    skippedOutbounds: const [],
  );

  Future<void> rightClick(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(name).first),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('桌面：这一行有名字和说明', (tester) async {
    await pumpSubscriptionRow(tester, entry: entry, configMissing: true);
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    // 说明代替了「更新失败」：这不是一次更新失败
    expect(find.byKey(const ValueKey('subscription_failure')), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：英文说明里不说 node', (tester) async {
    await pumpSubscriptionRow(tester, entry: entry, configMissing: true, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text("Can’t read the config file. Update to use it."), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：右键菜单里有更新和删除', (tester) async {
    await pumpSubscriptionRow(tester, entry: entry, configMissing: true);
    await tester.pumpAndSettle();
    await rightClick(tester);
    expect(find.text('更新订阅'), findsOneWidget);
    expect(find.text('编辑订阅'), findsOneWidget);
    expect(find.text('删除订阅'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：更新成功后说明消失，行恢复平常的样子', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      fetcher: (profile) async => ok(profile.url),
    );
    await tester.pumpAndSettle();
    expect(find.text(note), findsOneWidget);
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(find.text(note), findsNothing);
    expect(find.text(name), findsOneWidget);
    expect(find.text('1 个节点'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：点这一行不换成当前订阅，先更新', (tester) async {
    var switched = 0;
    var fetched = 0;
    final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      onTap: () => switched++,
      fetcher: (profile) {
        fetched++;
        return fetch.future;
      },
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pump();
    expect(switched, 0);
    expect(fetched, 1);
    await tester.runAsync(() async => fetch.complete(ok('https://example.com/sub')));
    // 写库、写配置文件在真实的事件循环里
    await waitUntil(tester, () => find.text(note).evaluate().isEmpty);
    await tester.pumpAndSettle();
    // 更新好了：再点就是平常的换成当前订阅
    await tester.tap(find.text(name));
    await tester.pump();
    expect(switched, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：更新失败后写出原因，点这一行仍是先更新，不换成当前订阅', (tester) async {
    var switched = 0;
    var fetched = 0;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      onTap: () => switched++,
      fetcher: (profile) async {
        fetched++;
        throw Exception('fetch failed');
      },
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    // 失败以后条目带上了库里的行，配置仍然没有读出来
    expect(cubit.state.entryOf(id)?.profile, isNotNull);
    expect(cubit.state.entryOf(id)?.singBox, isNull);
    expect(find.byKey(const ValueKey('subscription_failure')), findsOneWidget, reason: '配置缺失时更新失败的原因也要写出来');
    await tester.tap(find.text(name));
    await tester.pump();
    expect(switched, 0, reason: '配置没有读出来的订阅不能被换成当前订阅');
    expect(fetched, 2, reason: '点这一行要发起更新');
    expect(find.text(note), findsOneWidget);
    await waitUntil(tester, () => cubit.state.entryOf(id)?.syncStatus == SyncStatus.error);
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('桌面：只改了名字，点这一行仍是先更新，不换成当前订阅', (tester) async {
    const renamed = '示例订阅 2';
    var switched = 0;
    var fetched = 0;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      onTap: () => switched++,
      fetcher: (profile) async {
        fetched++;
        throw Exception('fetch failed');
      },
    );
    await tester.pumpAndSettle();
    // 编辑订阅只改名称：缓存里换上新的行，配置仍然没有读出来
    cubit.updateCachedProfile(id, ProfileEntry(id: id, userOrder: 0, name: renamed, url: 'https://example.com/sub'));
    await tester.pumpAndSettle();
    expect(find.text(renamed), findsOneWidget);
    await tester.tap(find.text(renamed));
    await tester.pump();
    expect(switched, 0, reason: '配置没有读出来的订阅不能被换成当前订阅');
    expect(fetched, 1, reason: '点这一行要发起更新');
    expect(find.text(note), findsOneWidget);
    await waitUntil(tester, () => cubit.state.entryOf(id)?.failure != null);
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('手机：这一块有名字和说明；点它先更新，不换成当前订阅；菜单里能更新、编辑、删除', (tester) async {
    var switched = 0;
    var fetched = 0;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      onTap: () => switched++,
      fetcher: (profile) async {
        fetched++;
        throw Exception('fetch failed');
      },
    );
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    // 读不出来不是更新失败
    expect(find.byKey(const ValueKey('subscription_failure_action')).hitTestable(), findsNothing);
    expect(find.bySemanticsLabel(RegExp('$name.*$note')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('subscription_more')));
    await tester.pumpAndSettle();
    expect(find.text('更新订阅'), findsOneWidget);
    expect(find.text('编辑订阅'), findsOneWidget);
    expect(find.text('删除订阅'), findsOneWidget);
    Navigator.of(tester.element(find.text('更新订阅'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text(name));
    await tester.pump();
    expect(switched, 0);
    expect(fetched, 1);
    await waitUntil(tester, () => cubit.state.entryOf(id)?.failure != null);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('subscription_failure_action')).hitTestable(), findsOneWidget);
    expect(find.text(note), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('手机：更新成功后说明消失，点它换成当前订阅', (tester) async {
    var switched = 0;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      entry: entry,
      configMissing: true,
      onTap: () => switched++,
      fetcher: (profile) async => ok(profile.url),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    expect(find.text(note), findsNothing);
    await tester.tap(find.text(name));
    await tester.pump();
    expect(switched, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
