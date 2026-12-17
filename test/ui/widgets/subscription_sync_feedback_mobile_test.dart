import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 订阅页「…」里的「更新订阅」：一次更新只告诉一次结果。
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

  final more = find.byKey(const ValueKey('subscription_more'));

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(more);
    await tester.pumpAndSettle();
  }

  Future<void> pickSync(WidgetTester tester, S l10n) async {
    await tester.tap(find.text(l10n.syncSubscription));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('更新还没结束时从已经打开的面板再选一次「更新订阅」：不再发起，结束后只告诉一次结果', (tester) async {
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
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 面板在更新开始之前打开（例如别处发起了同一个订阅的更新），留到更新开始以后再选
    await openSheet(tester);
    syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);
    await waitUntil(tester, () => calls == 1);
    await pickSync(tester, l10n);
    expect(calls, 1);

    await tester.runAsync(() async {
      fetch.completeError(TimeoutException('slow'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitUntil(tester, () => row.cubit.state.entryOf(row.id)?.syncStatus == SyncStatus.error);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(said, hasLength(1), reason: '一次更新只告诉一次，实际播报了：$said');
  });
}
