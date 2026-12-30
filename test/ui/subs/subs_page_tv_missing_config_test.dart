import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

/// 电视：配置文件读不出来的订阅。卡片上有名字和「更新后可用」，按确认键先更新，不换成当前订阅；更新失败了写原因。
void main() {
  testWidgets('写出名字和说明；按确认键更新，不换成当前订阅；能删除', (tester) async {
    final page = await pumpSubsTv(tester, ids: [1, 2], currentId: 1, names: {1: '示例订阅'}, locale: const Locale('zh'));
    final card = find.byKey(const ValueKey('tv-sub-card-2'));
    Finder inCard(String text) => find.descendant(of: card, matching: find.textContaining(text));
    SubscriptionItemEntry entry({SyncFailure? failure}) => SubscriptionItemEntry(
      profile: const ProfileEntry(id: 2, userOrder: 2, name: '示例订阅 2', url: 'https://example.com/sub'),
      syncStatus: SyncStatus.error,
      failure: failure,
    );
    page.items.putMissing(entry());
    await settleFrames(tester);
    expect(inCard('示例订阅 2'), findsOneWidget);
    expect(inCard('配置文件读不到，更新后可用'), findsOneWidget);
    expect(inCard('更新失败'), findsNothing, reason: '读不出来不是更新失败');

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(page.items.synced, [2]);
    expect(page.subs.selected, isEmpty);

    page.items.putMissing(entry(failure: SyncFailure.timeout));
    await settleFrames(tester);
    expect(inCard('更新失败'), findsOneWidget);
    expect(inCard('配置文件读不到，更新后可用'), findsOneWidget);

    // 有了配置：按确认键换成当前订阅
    page.items.put(entry());
    await settleFrames(tester);
    await press(tester, LogicalKeyboardKey.select);
    expect(page.items.synced, [2]);
    expect(page.subs.selected, [2]);

    page.items.putMissing(entry());
    await settleFrames(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.textContaining('示例订阅 2'), findsWidgets);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(page.subs.deleted, [2]);
  });
}
