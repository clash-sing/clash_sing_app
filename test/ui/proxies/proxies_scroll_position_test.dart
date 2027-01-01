import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 节点很多时，换排法、换组、搜索以后停在哪里：最上面露着的还是同一个节点，一帧都不空白。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  const all = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android});
  late ProxiesScrollRig rig;

  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().proxiesViewMode = 1;
    rig = ProxiesScrollRig();
  });

  Future<void> chooseView(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(const ValueKey('proxies-view-inline')));
    await tester.pumpAndSettle();
    await tester.tap(label == '单列' ? find.text(label).last : find.textContaining(RegExp('^[双多]列')).last);
    await tester.pump();
  }

  testWidgets('单列换成多列、再换回来：最上面还是同一个节点，每一帧都看得见节点', (tester) async {
    await rig.open(tester, {'proxy': nodes(300), 'second': nodes(3)});
    nodePosition(tester).jumpTo(6000);
    await tester.pump();
    final top = topNodes(tester).single;

    await chooseView(tester, '多列');
    final toGrid = await framesOfTop(tester);
    expect(find.byType(GridView), findsOneWidget);
    expect(toGrid, everyElement(contains(top)));

    await chooseView(tester, '单列');
    final toList = await framesOfTop(tester);
    expect(find.byType(ListView), findsOneWidget);
    expect(toList, everyElement([top]));
  }, variant: all);

  testWidgets('换成多列以后没有再滚，换排序方式，再换回单列：最上面是换回之前露在最上面那一排里的节点', (tester) async {
    // 订阅里的顺序是倒着的：按名称排以后，每个节点都换了地方
    await rig.open(tester, {'proxy': nodes(300).reversed.toList(), 'second': nodes(3)});
    nodePosition(tester).jumpTo(6000);
    await tester.pump();
    await chooseView(tester, '多列');
    await tester.pumpAndSettle();
    final pixels = nodePosition(tester).pixels;
    final before = topNodes(tester);

    await tester.tap(find.byKey(const ValueKey('proxies-sort-inline')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('名称').last);
    await tester.pumpAndSettle();
    expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.name, reason: '前提：换了排序方式');
    expect(nodePosition(tester).pixels, pixels, reason: '换排序方式不改变滚动位置');
    final row = topNodes(tester);
    expect(row.toSet().intersection(before.toSet()), isEmpty, reason: '前提：这个位置上换成了别的节点');

    await chooseView(tester, '单列');
    for (final top in await framesOfTop(tester)) {
      expect(row, contains(top.single), reason: '换回单列以后，最上面不是换之前最上面那一排里的节点');
    }
  }, variant: all);

  testWidgets('靠近末尾时换成多列：停在末尾，不空白也不弹；换回来还是原来那个节点', (tester) async {
    await rig.open(tester, {'proxy': nodes(100), 'second': nodes(3)});
    nodePosition(tester).jumpTo(3000);
    await tester.pump();
    final top = topNodes(tester).single;
    await chooseView(tester, '多列');
    final positions = <double>{};
    for (var i = 0; i < 40; i++) {
      expect(topNodes(tester), isNotEmpty, reason: '第 $i 帧');
      expect(find.text(top), findsOneWidget, reason: '第 $i 帧');
      positions.add(nodePosition(tester).pixels);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(positions, hasLength(1), reason: '一次摆好，之后不动');
    await chooseView(tester, '单列');
    expect(await framesOfTop(tester), everyElement([top]));
  }, variant: all);

  testWidgets('触控的单列每行高矮不一：换到单列时也是同一个节点在最上面', (tester) async {
    SettingsStorage().proxiesViewMode = 0;
    // 三种行：一行名字、两段名字、折成两行的长名字
    final mixed = [
      for (final (name, delay) in nodes(400))
        (
          switch (int.parse(name.substring(5)) % 3) {
            0 => name,
            1 => '$name | 示例',
            _ => '$name ${'很长的名字' * 30}',
          },
          delay,
        ),
    ];
    await rig.open(tester, {'proxy': mixed, 'second': nodes(3)});
    nodePosition(tester).jumpTo(2600);
    await tester.pump();
    final top = topNodes(tester).first;
    await chooseView(tester, '单列');
    expect(await framesOfTop(tester), everyElement([top]));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('多列时拖窗口的宽度：一直看得到原来最上面的那个节点；拖回原来的宽度，还停在原处', (tester) async {
    SettingsStorage().proxiesViewMode = 0;
    await rig.open(tester, {'proxy': nodes(1000), 'second': nodes(3)});
    nodePosition(tester).jumpTo(4004);
    await tester.pump();
    final start = topNodes(tester);
    final position = nodePosition(tester).pixels;
    for (final width in [980.0, 1100.0, 1400.0, 1700.0, 1100.0, 640.0, 520.0, 700.0, 900.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pump();
      expect(topNodes(tester), contains(start.first), reason: '宽 $width，第一帧');
      await tester.pumpAndSettle();
      expect(topNodes(tester), contains(start.first), reason: '宽 $width');
    }
    expect(topNodes(tester), start);
    expect(nodePosition(tester).pixels, closeTo(position, 60));
  }, variant: all);

  for (final mode in [0, 1]) {
    testWidgets('换到别的组再回来：位置一点不差（${mode == 0 ? '多列' : '单列'}）', (tester) async {
      SettingsStorage().proxiesViewMode = mode;
      await rig.open(tester, {'proxy': nodes(1000), 'second': nodes(3)});
      nodePosition(tester).jumpTo(1234);
      await tester.pump();
      await tester.tap(find.text('second'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('proxy'));
      await tester.pump();
      expect(nodePosition(tester).pixels, 1234);
      await tester.pumpAndSettle();
      expect(nodePosition(tester).pixels, 1234);
    }, variant: all);
  }

  testWidgets('在另一组里搜索，再回到滚得很深的组：不停在末尾外面', (tester) async {
    await rig.open(tester, {'proxy': nodes(1000), 'second': nodes(1000)});
    nodePosition(tester).jumpTo(20000);
    await tester.pump();
    await tester.tap(find.text('second'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'node-03');
    await tester.pumpAndSettle();
    await tester.tap(find.text('proxy'));
    await tester.pump();
    expect(await framesOfTop(tester), everyElement(['node-0300']));
  }, variant: all);

  testWidgets('主页的节点滚下去以后把窗口拖宽：不停在末尾外面', (tester) async {
    await rig.open(
      tester,
      {
        'proxy': [for (var i = 0; i < 90; i++) ('组-$i', 0), ...nodes(5)],
        for (var i = 0; i < 90; i++) '组-$i': nodes(2),
      },
      size: const Size(800, 420),
      page: const ProxiesPageMobile(embedded: true, group: 'proxy'),
    );
    nodePosition(tester).jumpTo(800);
    await tester.pump();
    tester.view.physicalSize = const Size(1500, 420);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final position = nodePosition(tester);
      expect(position.pixels, inInclusiveRange(0, position.maxScrollExtent), reason: '第 $i 帧');
      expect(topNodes(tester), isNotEmpty, reason: '第 $i 帧');
    }
  }, variant: windows);

  testWidgets('搜索：每次都从第一条结果看起；清空以后回到原来的地方', (tester) async {
    await rig.open(tester, {'proxy': nodes(1000), 'second': nodes(3)});
    nodePosition(tester).jumpTo(20000);
    await tester.pump();
    final before = topNodes(tester);
    await tester.enterText(find.byType(TextField), 'node-0');
    await tester.pump();
    expect(topNodes(tester), ['node-0000']);
    nodePosition(tester).jumpTo(2000);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'node-03');
    await tester.pump();
    expect(topNodes(tester), ['node-0300']);
    // 只多打了一个空格：结果没变，不动
    nodePosition(tester).jumpTo(1000);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'node-03 ');
    await tester.pump();
    expect(nodePosition(tester).pixels, 1000);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(topNodes(tester), before);
    await tester.pumpAndSettle();
    expect(topNodes(tester), before);
    expect(nodePosition(tester).pixels, 20000);
  }, variant: all);

  testWidgets('换到另一个订阅，代理组同名：从头看起，不停在末尾外面', (tester) async {
    await rig.open(tester, {'proxy': nodes(1000), 'second': nodes(3)});
    nodePosition(tester).jumpTo(20000);
    await tester.pumpAndSettle();
    // 换订阅时节点先撤掉，读到新的订阅以后再出来
    rig.useProfile(2);
    await tester.pumpAndSettle();
    expect(nodeList, findsNothing);
    rig.show({'proxy': nodes(60), 'second': nodes(3)});
    await tester.pump();
    expect(await framesOfTop(tester), everyElement(['node-0000']));
  }, variant: all);

  for (final mode in [0, 1]) {
    testWidgets('按延迟排序，测速结果让顺序变了：正在看的那一行留在原处（${mode == 0 ? '多列' : '单列'}）', (tester) async {
      SettingsStorage().proxiesViewMode = mode;
      SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
      await rig.open(tester, {'proxy': nodes(300, (i) => 100 + i), 'second': nodes(3)});
      // 停在两行之间：露着的第一行不正好贴着列表的上边
      nodePosition(tester).jumpTo(1234);
      await tester.pump();
      final top = topNodes(tester).first;
      final y = tester.getTopLeft(find.text(top)).dy;
      // 倒过来排：这一行从前面挪到了后面
      rig.show({'proxy': nodes(300, (i) => 1000 - i), 'second': nodes(3)});
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(topNodes(tester), contains(top), reason: '第 $i 帧');
      }
      expect(tester.getTopLeft(find.text(top)).dy, closeTo(y, 1));
    }, variant: all);
  }

  testWidgets('按延迟排序，列表还在滑的时候顺序变了：接着往下滑，不跳回原来的位置', (tester) async {
    // 多列的行高写死：顺序变了，列表的总长不变，框架自己不会让滑动从新的位置接着来
    SettingsStorage().proxiesViewMode = 0;
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
    await rig.open(tester, {'proxy': nodes(1200, (i) => 100 + i), 'second': nodes(3)});
    await tester.fling(nodeList, const Offset(0, -300), 2000);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final before = nodePosition(tester).pixels;
    // 前后两半对调：正在看的那一行落在列表中间，前后都还有地方滑
    rig.show({'proxy': nodes(1200, (i) => 100 + (i + 600) % 1200), 'second': nodes(3)});
    await tester.pump(const Duration(milliseconds: 16));
    var last = nodePosition(tester).pixels;
    expect(last, greaterThan(before + 3000));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = nodePosition(tester).pixels;
      expect(now, greaterThan(last), reason: '第 $i 帧');
      last = now;
    }
    await tester.pumpAndSettle();
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.macOS}));

  testWidgets('按延迟排序，停在最上面时顺序变了：还停在最上面，看到的是最快的那个', (tester) async {
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
    await rig.open(tester, {'proxy': nodes(300, (i) => 100 + i), 'second': nodes(3)});
    rig.show({'proxy': nodes(300, (i) => 1000 - i), 'second': nodes(3)});
    await tester.pumpAndSettle();
    expect(nodePosition(tester).pixels, 0);
    expect(topNodes(tester), ['node-0299']);
  }, variant: all);
}
