import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/subscription_row_harness.dart';

/// 库里有这条订阅、配置文件却不在（例如重装时配置文件被删了、数据库留着）：
/// 鼠标操作的平台的订阅表里照样有这一行，能更新、能删；更新成功后恢复成平常的样子。
/// 触控的平台不变。
void main() {
  const name = '示例订阅';
  const note = '配置文件不在，更新后可用';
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
    expect(find.text('Config file missing. Update to use it.'), findsOneWidget);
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

  testWidgets('手机：仍然不显示这种订阅', (tester) async {
    await pumpSubscriptionRow(tester, entry: entry, configMissing: true);
    await tester.pumpAndSettle();
    expect(find.text(name), findsNothing);
    expect(find.text(note), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
