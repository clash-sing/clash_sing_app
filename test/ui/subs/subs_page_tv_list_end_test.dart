import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import 'subs_page_tv_harness.dart';

/// 订阅一屏放不下时的滚动：焦点走到哪张卡片，整张卡片（连同放大的描边）都在屏幕里；
/// 走到最后一项「添加订阅」时，列表滚到底，下面留出安全区。
void main() {
  const down = LogicalKeyboardKey.arrowDown;
  final add = find.byKey(const ValueKey('tv-web-import-entry'));

  void expectAddAtEnd(WidgetTester tester) {
    final surface = find.descendant(of: add, matching: find.byType(TvSurface));
    expect(Focus.of(tester.element(surface)).hasPrimaryFocus, isTrue);
    expectListEnd(tester, add);
  }

  testWidgets('从最后一张卡片按 ↓', (tester) async {
    await pumpSubsTv(tester, ids: [1, 2, 3, 4, 5], currentId: 3);
    await press(tester, down, 3);
    expectAddAtEnd(tester);
  });

  testWidgets('从最后一个「删除」按 ↓', (tester) async {
    await pumpSubsTv(tester, ids: [1, 2, 3, 4, 5], currentId: 3);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, down, 6);
    expectAddAtEnd(tester);
  });

  testWidgets('上下键走到的每张卡片都整张露出来', (tester) async {
    const ids = [1, 2, 3, 4, 5, 6];
    await pumpSubsTv(tester, ids: ids, currentId: 1);

    void expectCardShown(int id) {
      final card = find.byKey(ValueKey('tv-sub-card-$id'));
      final surface = find.descendant(of: card, matching: find.byType(TvSurface)).first;
      expect(tester.widget<TvSurface>(surface).focused, isTrue, reason: '焦点应该在第 $id 张卡片上');
      expectNotClipped(tester, card);
    }

    for (final id in ids.skip(1)) {
      await press(tester, down);
      expectCardShown(id);
    }
    for (final id in ids.reversed.skip(1)) {
      await press(tester, LogicalKeyboardKey.arrowUp);
      expectCardShown(id);
    }
  });

  testWidgets('在胶囊这一列里上下走，走到的胶囊连同放大的描边都在屏幕里', (tester) async {
    const ids = [1, 2, 3, 4, 5, 6];
    await pumpSubsTv(tester, ids: ids, currentId: 1);
    await press(tester, LogicalKeyboardKey.arrowRight);
    final chips = [
      for (final id in ids) ...['tv-sub-update-$id', 'tv-sub-delete-$id'],
    ];

    void expectChipShown(String key) {
      final chip = find.byKey(ValueKey(key));
      final surface = find.descendant(of: chip, matching: find.byType(TvSurface)).first;
      expect(tester.widget<TvSurface>(surface).focused, isTrue, reason: '焦点应该在 $key 上');
      expectNotClipped(tester, chip);
    }

    for (final key in chips.skip(1)) {
      await press(tester, down);
      expectChipShown(key);
    }
    for (final key in chips.reversed.skip(1)) {
      await press(tester, LogicalKeyboardKey.arrowUp);
      expectChipShown(key);
    }
  });

  testWidgets('删除以后隔一会儿卡片才消失（要先写好配置）：接过焦点的那张仍整张露出来', (tester) async {
    final page = await pumpSubsTv(tester, ids: [1, 2, 3, 4, 5], currentId: 1);
    // 先走到底再回来，列表停在「第一张的『删除』刚好露出来」的位置
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, down, 10);
    expectAddAtEnd(tester);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowUp, 7);
    final surface = find.descendant(of: find.byKey(const ValueKey('tv-sub-delete-1')), matching: find.byType(TvSurface)).first;
    expect(tester.widget<TvSurface>(surface).focused, isTrue);
    final position = Scrollable.of(tester.element(surface)).position;
    expect(position.pixels, greaterThan(0), reason: '列表停在最上面，测不出');

    page.subs.deleteDelay = const Duration(milliseconds: 400);
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    await settleFrames(tester);
    expect(page.subs.deleted, [1]);
    final card = find.byKey(const ValueKey('tv-sub-card-2'));
    final next = find.descendant(of: card, matching: find.byType(TvSurface)).first;
    expect(tester.widget<TvSurface>(next).focused, isTrue, reason: '焦点应该在第 2 张卡片上');
    expectNotClipped(tester, card);
  });

  group('大字号下更新失败，卡片多出一行、变高', () {
    const ids = [1, 2, 3, 4, 5];

    SubscriptionItemEntry entry(int id, {SyncFailure? failure}) => SubscriptionItemEntry(
          // 带上流量，正文和右边的胶囊差不多高：多出一行时卡片才会变高
          profile: ProfileEntry(
            id: id,
            userOrder: id,
            name: '示例订阅 $id',
            url: 'https://example.com/sub',
            totalBytes: 100 << 30,
            uploadBytes: 0,
            downloadBytes: 10 << 30,
          ),
          syncStatus: failure == null ? SyncStatus.success : SyncStatus.error,
          failure: failure,
        );

    Future<SubsTvHarness> pump(WidgetTester tester) async {
      final page = await pumpSubsTv(tester, ids: ids, currentId: 1, textScale: 2);
      for (final id in ids) {
        page.items.put(entry(id));
      }
      await settleFrames(tester);
      return page;
    }

    testWidgets('焦点在这张卡片上：变高以后仍然整张露出来', (tester) async {
      final page = await pump(tester);
      final card = find.byKey(const ValueKey('tv-sub-card-4'));
      await press(tester, down, 3);
      expectNotClipped(tester, card);
      final before = tester.getSize(card).height;

      page.items.put(entry(4, failure: SyncFailure.timeout));
      await settleFrames(tester);
      expect(tester.getSize(card).height, greaterThan(before), reason: '卡片没有变高，测不出');
      expectNotClipped(tester, card);
    });

    testWidgets('焦点在「添加订阅」上：列表仍然滚到底', (tester) async {
      final page = await pump(tester);
      await press(tester, down, 5);
      expectAddAtEnd(tester);

      page.items.put(entry(5, failure: SyncFailure.timeout));
      await settleFrames(tester);
      expectAddAtEnd(tester);
    });

    testWidgets('列表已经滚开、焦点在屏幕外：别的订阅变了，列表不跳回去', (tester) async {
      final page = await pump(tester);
      final position = Scrollable.of(tester.element(find.byKey(const ValueKey('tv-sub-card-5')))).position;
      position.jumpTo(position.maxScrollExtent);
      await settleFrames(tester);
      page.items.put(entry(2, failure: SyncFailure.timeout));
      await settleFrames(tester);
      expect(position.pixels, greaterThan(300));
    });
  });
}
