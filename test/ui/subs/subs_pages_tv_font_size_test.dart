import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_min_font.dart';
import 'subs_page_tv_harness.dart';
import 'web_import_page_tv_harness.dart';

/// 电视的订阅页和「用手机添加订阅」页：画出来的字都不小于电视上最小的字号。
void main() {
  testWidgets('订阅页：有流量和到期、更新失败、没有提供流量信息的订阅，删除确认框', (tester) async {
    final page = await pumpSubsTv(tester, ids: [1, 2, 3], currentId: 1, names: {3: '示例订阅 3'});
    for (final (id, failure) in [(1, null), (2, SyncFailure.timeout)]) {
      page.items.put(SubscriptionItemEntry(
        profile: ProfileEntry(
          id: id,
          userOrder: id,
          name: '示例订阅 $id',
          url: 'https://example.com/sub',
          lastUpdated: DateTime(2030),
          outboundsCount: 12,
          uploadBytes: 1 << 30,
          downloadBytes: 9 << 30,
          totalBytes: 100 << 30,
          expireAt: DateTime(2031).millisecondsSinceEpoch ~/ 1000,
        ),
        syncStatus: failure == null ? SyncStatus.success : SyncStatus.error,
        failure: failure,
      ));
    }
    await settleFrames(tester);
    expectTvFontSizes(tester);

    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byType(AlertDialog), findsOneWidget);
    expectTvFontSizes(tester);
  });

  testWidgets('「用手机添加订阅」页：等待、导入中、成功', (tester) async {
    final page = await pumpWebImportTv(tester);
    expectTvFontSizes(tester);
    await page.submit(tester);
    expectTvFontSizes(tester);
    await page.succeed(tester, skipped: 3);
    expectTvFontSizes(tester);
    // 几秒后自动返回的计时器走完
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('「用手机添加订阅」页：失败', (tester) async {
    final page = await pumpWebImportTv(tester);
    await page.submit(tester);
    await page.fail(tester, Exception('example'));
    expectTvFontSizes(tester);
  });
}
