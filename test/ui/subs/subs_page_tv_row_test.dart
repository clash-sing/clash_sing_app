import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

/// 电视订阅行的样子：行高、按钮离边多远、名称和流量在行里的位置。
void main() {
  Future<void> pump(WidgetTester tester, {required int currentId}) async {
    final page = await pumpSubsTv(
      tester,
      ids: [1, 2],
      currentId: currentId,
      names: {1: '示例订阅', 2: 'node-a'},
    );
    for (final id in [1, 2]) {
      page.items.put(SubscriptionItemEntry(
        profile: ProfileEntry(
          id: id,
          userOrder: id,
          name: id == 1 ? '示例订阅' : 'node-a',
          url: 'https://example.com/sub',
          outboundsCount: 12,
          totalBytes: 123 << 30,
          uploadBytes: 0,
          downloadBytes: 0,
        ),
        syncStatus: SyncStatus.success,
      ));
    }
    await settleFrames(tester);
  }

  testWidgets('一行高 132；两颗按钮离行的上下边 14、右边 18', (tester) async {
    await pump(tester, currentId: 1);
    // 看没有焦点的那一行：有焦点的会放大
    final update = tester.getRect(find.byKey(const ValueKey('tv-sub-update-2')));
    final delete = tester.getRect(find.byKey(const ValueKey('tv-sub-delete-2')));
    final row = tester.getRect(find.byKey(const ValueKey('tv-sub-card-2')));
    expect(row.height, 132);
    expect(update.top - row.top, 14);
    expect(row.bottom - delete.bottom, 14);
    expect(row.right - update.right, 18);
  });

  for (final current in [true, false]) {
    testWidgets('名称那一段和流量那一段都在行里上下居中（${current ? '当前订阅' : '别的订阅'}）', (tester) async {
      await pump(tester, currentId: current ? 2 : 1);
      final row = find.byKey(const ValueKey('tv-sub-card-2'));
      final middle = tester.getRect(row).center.dy;
      final name = tester.getRect(find.descendant(of: row, matching: find.text('node-a')));
      final note = tester.getRect(find.descendant(of: row, matching: find.textContaining('proxies')));
      expect((name.top + note.bottom) / 2, closeTo(middle, 0.6));
      final numbers = tester.getRect(find.descendant(of: row, matching: find.byType(SubscriptionReadout)));
      expect(numbers.center.dy, closeTo(middle, 0.6));
    });
  }
}
