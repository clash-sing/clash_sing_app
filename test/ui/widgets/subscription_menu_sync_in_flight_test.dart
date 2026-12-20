import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 鼠标操作的平台：一个订阅正在更新时，菜单里的「更新订阅」和行尾的键一样不再起作用。
void main() {
  /// 读屏播报了哪几句。
  List<String> captureAnnouncements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
      final map = (message as Map).cast<String, dynamic>();
      if (map['type'] == 'announce') said.add(((map['data'] as Map)['message']) as String);
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    return said;
  }

  Future<void> openByRightClick(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(kRowName).first),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pick(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('更新还没结束时从右键菜单再选一次「更新订阅」：结束后读屏只播报一句', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final said = captureAnnouncements(tester);
      var calls = 0;
      // 抓取什么时候结束由测试决定。Completer 在真实的事件循环里建
      final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      final row = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) {
          calls++;
          return fetch.future;
        },
      );
      final l10n = S.of(tester.element(subscriptionRowFinder));

      // 第一次：不在更新，菜单里的「更新订阅」照常发起
      await openByRightClick(tester);
      await pick(tester, l10n.syncSubscription);
      await waitUntil(tester, () => calls == 1);
      await tester.pump();
      expect(row.cubit.state.entryOf(row.id)!.syncStatus, SyncStatus.loading);
      expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: '行尾的三颗键换成了进度指示');

      // 更新中：右键再选一次
      await openByRightClick(tester);
      await pick(tester, l10n.syncSubscription);
      expect(calls, 1);

      await tester.runAsync(() async {
        fetch.completeError(TimeoutException('slow'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await waitUntil(tester, () => row.cubit.state.entryOf(row.id)?.syncStatus == SyncStatus.error);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(said, hasLength(1), reason: '一次更新只播报一次，实际播报了：$said');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('更新还没结束时从「更多」键的菜单再选一次：同一份菜单，同样只播报一句', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final said = captureAnnouncements(tester);
      var calls = 0;
      final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      final row = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) {
          calls++;
          return fetch.future;
        },
      );
      final context = tester.element(subscriptionRowFinder);
      final l10n = S.of(context);

      // 「更多」键在更新期间不画（换成了进度指示），所以菜单在更新开始之前打开、留到更新开始以后再选
      await hoverSubscriptionRow(tester, find.text(kRowName));
      await tester.tap(find.byKey(const ValueKey('subscription_more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);
      await waitUntil(tester, () => calls == 1);
      await pick(tester, l10n.syncSubscription);
      expect(calls, 1);

      await tester.runAsync(() async {
        fetch.completeError(TimeoutException('slow'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await waitUntil(tester, () => row.cubit.state.entryOf(row.id)?.syncStatus == SyncStatus.error);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(said, hasLength(1), reason: '一次更新只播报一次，实际播报了：$said');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
