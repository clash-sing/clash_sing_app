import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

/// 电视订阅行的样子：行高、按钮离边多远、名称和大数字的基线。
void main() {
  double baselineOf(WidgetTester tester, Finder text) {
    final box = tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)).first,
    );
    final drop = box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
    return MatrixUtils.transformPoint(box.getTransformTo(null), Offset(0, drop)).dy;
  }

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
    testWidgets('订阅名和流量的大数字在同一条基线上（${current ? '当前订阅' : '别的订阅'}）', (tester) async {
      await pump(tester, currentId: current ? 2 : 1);
      final row = find.byKey(const ValueKey('tv-sub-card-2'));
      final name = find.descendant(of: row, matching: find.text('node-a'));
      final number = find.descendant(of: row, matching: find.text('123'));
      expect(number, findsOneWidget);
      expect(baselineOf(tester, name), closeTo(baselineOf(tester, number), 0.6));
    });
  }
}
