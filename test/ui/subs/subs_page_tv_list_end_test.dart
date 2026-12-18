import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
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
}
