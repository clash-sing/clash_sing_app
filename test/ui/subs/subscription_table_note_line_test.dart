import 'dart:convert';

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/subscription_row_harness.dart';

/// 鼠标操作的平台的订阅表：一行下面的「更新失败」「跳过 N 个节点」那一小行贴着自己那一行，
/// 和下一行隔得开，看得出是哪个订阅的。
void main() {
  SubscriptionFetchResult ok(String url, List<SkippedOutbound> skipped) => SubscriptionFetchResult(
    singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
    name: kRowName,
    outboundsCount: 1,
    lastUpdated: 1700000000000,
    subscribeUrl: url,
    webPageUrl: '',
    isLocalFile: false,
    skippedOutbounds: skipped,
  );

  /// [line] 那一小行的字离这一行的第二行字（节点数）多远，离这一行的下边多远。
  (double, double) gaps(WidgetTester tester, Finder line) {
    final rowRect = tester.getRect(find.byType(SubscriptionTableRow));
    final count = tester.getRect(find.textContaining('个节点').first);
    final note = tester.getRect(find.descendant(of: line, matching: find.byType(Text)).first);
    return (note.top - count.bottom, rowRect.bottom - note.bottom);
  }

  testWidgets('更新失败：那一行离自己这一行近，离下一行（这一行的下边）远', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => throw Exception('network down'),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('subscription_failure'));
    final (above, below) = gaps(tester, line);
    expect(above, lessThan(below), reason: '上 $above，下 $below');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('「重试」是次要按钮的浅蓝底，不是一块灰；这一行选中时底也是浅蓝，按钮仍看得出来', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async => throw Exception('network down'),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final row = find.byType(SubscriptionTableRow);
    final current = tester.widget<SubscriptionFailureLine>(find.byType(SubscriptionFailureLine)).highlighted;
    final fill = tester.widget<Capsule>(find.byKey(const ValueKey('subscription_failure_action'))).color;
    final light = DesktopLook.fill(AppTone.of(tester.element(row)));
    expect(fill, current ? isNot(light) : light);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('跳过了节点：同样', (tester) async {
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) async =>
          ok(profile.url, const [SkippedOutbound(tag: 'node-a', type: 'vless', reason: 'invalid uuid')]),
    );
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('subscription_skipped'));
    final (above, below) = gaps(tester, line);
    expect(above, lessThan(below), reason: '上 $above，下 $below');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
