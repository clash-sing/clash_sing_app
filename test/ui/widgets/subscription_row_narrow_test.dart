import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/rendering.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 鼠标操作的平台上，订阅那一行窄的时候：行尾只留「…」，到期日期仍写得全。
void main() {
  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 600);
    addTearDown(tester.view.reset);
    await pumpSubscriptionRow(
      tester,
      entry: ProfileEntry(
        id: 0,
        userOrder: 0,
        name: kRowName,
        url: 'https://example.com/sub',
        expireAt: DateTime(2030, 3, 1).millisecondsSinceEpoch ~/ 1000,
        uploadBytes: 0,
        downloadBytes: 20 * 1024 * 1024 * 1024,
        totalBytes: 100 * 1024 * 1024 * 1024,
      ),
    );
  }

  final date = find.textContaining('2030-03-01');
  final sync = find.byKey(const ValueKey('subscription_sync'));
  bool cut(WidgetTester tester) => tester
      .renderObject<RenderParagraph>(find.descendant(of: date, matching: find.byType(RichText)))
      .didExceedMaxLines;

  testWidgets('最窄的窗口：到期日期写得全，行尾只有「…」', (tester) async {
    await pump(tester, minimumWindowSize.width - DesktopSidebar.railWidth - 24);
    expect(cut(tester), isFalse);
    await hoverSubscriptionRow(tester, find.text(kRowName));
    expect(sync, findsNothing);
    final more = tester.getRect(find.byKey(const ValueKey('subscription_more')));
    expect(tester.getRect(date).right, lessThanOrEqualTo(more.left));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('够宽：名字、到期、三颗键在同一行', (tester) async {
    await pump(tester, 1000);
    expect(cut(tester), isFalse);
    await hoverSubscriptionRow(tester, find.text(kRowName));
    expect(tester.getRect(date).left, greaterThan(tester.getRect(find.text(kRowName)).right));
    expect(tester.getRect(date).right, lessThanOrEqualTo(tester.getRect(sync).left));
  }, variant: TargetPlatformVariant.desktop());
}
