import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

void main() {
  void put(FakeItemCubit items, int id, SyncStatus status, {SyncFailure? failure}) {
    final entry = items.state.items[id]!;
    items.emit(SubscriptionItemsState(items: {
      ...items.state.items,
      id: SubscriptionItemEntry(profile: entry.profile, syncStatus: status, failure: failure),
    }));
  }

  testWidgets('更新中：卡片里没有转圈，订阅名不移动', (tester) async {
    final page = await pumpSubsTv(tester, ids: [1, 2], currentId: 1, names: {1: '示例订阅', 2: 'node-a'});
    final before = tester.getTopLeft(find.text('示例订阅'));

    put(page.items, 1, SyncStatus.loading);
    await settleFrames(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.getTopLeft(find.text('示例订阅')), before);
  });

  testWidgets('更新失败：原因照常写在卡片上', (tester) async {
    final page = await pumpSubsTv(tester, ids: [1, 2], currentId: 1, names: {1: '示例订阅', 2: 'node-a'});

    put(page.items, 1, SyncStatus.error, failure: SyncFailure.timeout);
    await settleFrames(tester);

    expect(find.byType(SyncNote), findsOneWidget);
    expect(tester.getSize(find.byType(SyncNote)).height, greaterThan(0));
    // 隔着几米看：字不小于电视上最小的一档，图标比字大一点
    final text = find.descendant(of: find.byType(SyncNote), matching: find.byType(Text));
    expect(tester.widget<Text>(text).style!.fontSize, greaterThanOrEqualTo(TvStyle.caption));
    final icon = find.descendant(of: find.byType(SyncNote), matching: find.byType(Icon));
    expect(tester.widget<Icon>(icon).size, greaterThan(tester.widget<Text>(text).style!.fontSize!));
  });
}
