import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/app_database.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、已连接：窗口矮、字号大，剩下的高度放不下两行节点时整页一起滚动，
/// 曲线和说明都不收起；平常的窗口里整页不滚动，节点列表占满剩下的高度。
void main() {
  setUp(SettingsStorage.mockInit);

  const windows = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  const nodes = ValueKey('home-nodes');
  const names = ['a-node-with-a-rather-long-name-that-wraps-onto-a-second-line', 'node-b', 'node-c'];

  Future<void> open(
    WidgetTester tester,
    Size size,
    double scale, {
    Locale locale = const Locale('zh'),
    SubscriptionItemEntry? entry,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(entry: entry, nodes: names);
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState());
    await tester.pump();
    await tester.pumpWidget(rig.page(textScale: scale, locale: locale));
    await tester.pumpAndSettle();
  }

  // 最小的窗口去掉图标侧栏和顶上那一条
  const short = Size(448, 568);

  testWidgets('最小的窗口、1.5 倍字号：节点那一段放得下表头和两行，滚下去看得到；曲线和说明还在', (tester) async {
    await open(tester, short, 1.65);
    expect(tester.takeException(), isNull);
    final context = tester.element(find.byKey(nodes));
    final height = tester.getSize(find.byKey(nodes)).height;
    expect(height, greaterThanOrEqualTo(deskExtent(context, 148)));
    expect(tester.getRect(find.byKey(nodes)).bottom, greaterThan(short.height), reason: '测试的前提：一屏放不下');
    expect(find.byKey(const ValueKey('home-wave')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-mode-hint')), findsOneWidget);
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(find.byKey(const ValueKey('home-header'))), scrollDelta: const Offset(0, 2000)),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(nodes)).bottom, moreOrLessEquals(short.height, epsilon: 0.5));
  }, variant: windows);

  testWidgets('窄窗口、1.5 倍字号：出站模式的词不缩小，左右至少留 6；出口放不下时写到下面一行', (tester) async {
    // 三个词缩小了能和出口挤在一排、不缩小放不下的宽度
    await open(tester, const Size(520, 568), 1.65);
    final grid = find.byKey(const ValueKey('mode-tiles'));
    final words = find.descendant(of: grid, matching: find.byType(RichText));
    final box = tester.getRect(grid);
    final rects = [for (final e in words.evaluate()) tester.getRect(find.byWidget(e.widget))];
    expect(rects, hasLength(3), reason: '测试的前提：三个词');
    // 三格等宽：一格的宽度减去字宽，就是左右一共留的空
    final cell = (box.width - 2 * Tiles.gap) / 3;
    for (final r in rects) {
      expect(cell - r.width, greaterThanOrEqualTo(12));
      expect(r.height, lessThan(box.height));
    }
    final exit = tester.getRect(find.byKey(const ValueKey('home-strip')));
    expect(exit.top, greaterThanOrEqualTo(box.bottom));
    // 自己占一行：地址用得上 220 宽，不按挤在一排里的 150 截断
    expect(exit.width, greaterThan(220));
    expect(exit.right, lessThanOrEqualTo(520));
  }, variant: windows);

  testWidgets('平常的窗口：整页不滚动，节点列表占满剩下的高度', (tester) async {
    await open(tester, const Size(624, 668), 1.1);
    expect(tester.getRect(find.byKey(nodes)).bottom, moreOrLessEquals(668, epsilon: 0.5));
    final top = tester.getRect(find.byKey(nodes)).top;
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(find.byKey(const ValueKey('home-header'))), scrollDelta: const Offset(0, 200)),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(nodes)).top, top);
  }, variant: windows);

  testWidgets('窗口从矮拉到高、再拉回来：节点列表是同一份，不重建', (tester) async {
    await open(tester, short, 1.65);
    final before = tester.element(find.byKey(const ValueKey('nodes-stub')));
    tester.view.physicalSize = const Size(448, 1100);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(nodes)).bottom, moreOrLessEquals(1100, epsilon: 0.5));
    expect(tester.element(find.byKey(const ValueKey('nodes-stub'))), same(before));
  }, variant: windows);

  testWidgets('字号大：出口 IP 和刷新键之间仍隔开 8', (tester) async {
    await open(tester, const Size(520, 568), 1.65);
    final refresh = tester.getRect(find.byKey(const ValueKey('exit-ip-refresh-body')));
    final chip = tester.getRect(find.byKey(const ValueKey('exit-ip-chip')));
    expect(refresh.left - chip.right, greaterThanOrEqualTo(8 - 0.01));
  }, variant: windows);

  testWidgets('字号大、英文：剩余流量和到期写得全，一行放不下时到期换到下一行', (tester) async {
    const gb = 1024 * 1024 * 1024;
    await open(
      tester,
      const Size(560, 568),
      1.2,
      locale: const Locale('en'),
      entry: SubscriptionItemEntry(
        profile: ProfileEntry(
          id: 1,
          userOrder: 0,
          name: 'example',
          url: 'https://example.com/sub',
          totalBytes: 200 * gb,
          downloadBytes: 37 * gb,
          uploadBytes: 0,
          expireAt: DateTime.now().add(const Duration(days: 48)).millisecondsSinceEpoch ~/ 1000,
        ),
        singBox: homeFixture(nodes: names),
        syncStatus: SyncStatus.success,
      ),
    );
    final line = find.byKey(const ValueKey('home-sub-line'));
    for (final part in ['163 GB left', 'Expires in']) {
      final text = find.descendant(of: line, matching: find.textContaining(part));
      expect(text, findsOneWidget, reason: '测试的前提');
      final p = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText), matchRoot: true).first,
      );
      expect(p.didExceedMaxLines, isFalse, reason: part);
    }
    expect(tester.takeException(), isNull);
  }, variant: windows);
}
