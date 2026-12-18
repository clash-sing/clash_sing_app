import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

/// 焦点从订阅页外面回到某一项时，那一项要整块看得见：离开期间列表可能多了、少了订阅，
/// 那一项会被推到屏幕外面。
void main() {
  Finder card(int id) => find.byKey(ValueKey('tv-sub-card-$id'), skipOffstage: false);
  Finder remove(int id) => find.byKey(ValueKey('tv-sub-delete-$id'), skipOffstage: false);
  final add = find.byKey(const ValueKey('tv-web-import-entry'), skipOffstage: false);
  final cancel = find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancel'));

  bool focusIn(WidgetTester tester, Finder finder) {
    final target = tester.element(finder);
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    var hit = identical(focused, target);
    focused.visitAncestorElements((e) {
      hit = hit || identical(e, target);
      return !hit;
    });
    return hit;
  }

  /// [finder] 整块在列表露出来的那一段里
  void expectInView(WidgetTester tester, Finder finder) {
    final list = tester.getRect(find.byType(ListView));
    final rect = tester.getRect(finder);
    expect(rect.top >= list.top && rect.bottom <= list.bottom, isTrue, reason: '拿着焦点的项没有整块露出来：$rect，列表是 $list');
  }

  double offsetOf(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

  List<int> range(int from, int to) => [for (var i = from; i <= to; i++) i];

  const ok = LogicalKeyboardKey.select;
  const down = LogicalKeyboardKey.arrowDown;
  const right = LogicalKeyboardKey.arrowRight;

  testWidgets('从「添加订阅」打开扫码页，加了一个订阅再回来：「添加订阅」拿着焦点，整块在屏幕里', (tester) async {
    final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 12);
    await press(tester, down);
    expect(focusIn(tester, add), isTrue);
    expectInView(tester, add);

    await press(tester, ok);
    expect(find.byKey(importPageKey), findsOneWidget);
    page.subs.replace(range(1, 13));
    await settleFrames(tester);
    page.router.pop();
    await settleFrames(tester);

    expect(find.byKey(importPageKey), findsNothing);
    expect(focusIn(tester, add), isTrue);
    expectInView(tester, add);
  });

  testWidgets('从扫码页回来，列表没有变：不滚', (tester) async {
    final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 12);
    await press(tester, down);
    final before = offsetOf(tester);
    await press(tester, ok);
    page.router.pop();
    await settleFrames(tester);

    expect(focusIn(tester, add), isTrue);
    expect(offsetOf(tester), before);
  });

  group('切到主屏期间', () {
    testWidgets('上面加了订阅：切回来时离开前的那张卡片整块看得见', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 6);
      await page.showBranch(tester, 0);
      page.subs.replace([...range(21, 26), ...range(1, 12)]);
      await settleFrames(tester);
      await page.showBranch(tester, 1);

      expect(focusIn(tester, card(6)), isTrue);
      expectInView(tester, card(6));
    });

    testWidgets('上面删了订阅：切回来时离开前的那张卡片整块看得见', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 20), currentId: 12);
      await page.showBranch(tester, 0);
      page.subs.replace([1, ...range(8, 20)]);
      await settleFrames(tester);
      await page.showBranch(tester, 1);

      expect(focusIn(tester, card(12)), isTrue);
      expectInView(tester, card(12));
    });

    testWidgets('列表没有变、卡片整块看得见：切回来时不滚', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 6);
      final before = offsetOf(tester);
      expect(before, greaterThan(0));
      await page.showBranch(tester, 0);
      await page.showBranch(tester, 1);

      expect(focusIn(tester, card(6)), isTrue);
      expect(offsetOf(tester), before);
    });
  });

  group('从删除确认框回来', () {
    Future<void> openDialog(WidgetTester tester) async {
      await press(tester, right);
      await press(tester, down);
      await press(tester, ok);
      expect(cancel, findsOneWidget);
    }

    testWidgets('确认框开着时上面加了订阅，按「取消」：「删除」胶囊拿着焦点，整块看得见', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 6);
      await openDialog(tester);
      page.subs.replace([...range(21, 26), ...range(1, 12)]);
      await settleFrames(tester);
      await press(tester, ok);

      expect(cancel, findsNothing);
      expect(focusIn(tester, remove(6)), isTrue);
      expectInView(tester, remove(6));
    });

    testWidgets('胶囊整颗看得见时按「取消」：不滚', (tester) async {
      await pumpSubsTv(tester, ids: range(1, 12), currentId: 1);
      // 走到第 5 张卡片的「删除」：它贴着列表的下沿
      await press(tester, right);
      await press(tester, down, 9);
      expect(focusIn(tester, remove(5)), isTrue);
      expectInView(tester, remove(5));
      final before = offsetOf(tester);
      await press(tester, ok);
      await press(tester, ok);

      expect(cancel, findsNothing);
      expect(focusIn(tester, remove(5)), isTrue);
      expect(offsetOf(tester), before);
    });

    testWidgets('确认删除：接过焦点的下一张卡片本来在屏幕外面，滚到整张看得见', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 1);
      await press(tester, right);
      await press(tester, down, 9);
      await press(tester, ok);
      await press(tester, down);
      await press(tester, ok);

      expect(page.subs.deleted, [5]);
      expect(focusIn(tester, card(6)), isTrue);
      expectInView(tester, card(6));
    });

    testWidgets('确认删除最后一个：焦点交给上一张卡片，整张看得见', (tester) async {
      final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 12);
      await openDialog(tester);
      await press(tester, down);
      await press(tester, ok);

      expect(page.subs.deleted, [12]);
      expect(focusIn(tester, card(11)), isTrue);
      expectInView(tester, card(11));
    });
  });

  testWidgets('回来过一次以后，方向键照旧只滚到刚好露出来，不滚到中间', (tester) async {
    final page = await pumpSubsTv(tester, ids: range(1, 12), currentId: 1);
    await page.showBranch(tester, 0);
    await page.showBranch(tester, 1);
    expect(focusIn(tester, card(1)), isTrue);

    await press(tester, down, 5);
    expect(focusIn(tester, card(6)), isTrue);
    final list = tester.getRect(find.byType(ListView));
    final rect = tester.getRect(card(6));
    expect(list.bottom - rect.bottom, lessThan(rect.height / 2), reason: '卡片在 $rect，列表是 $list');
  });
}
