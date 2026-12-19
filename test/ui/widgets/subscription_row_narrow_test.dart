import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/rendering.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 鼠标操作的平台上，订阅那一行窄的时候：用量换到名字下面一行，不截断。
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

  testWidgets('最窄的窗口：到期日期写得全，三颗键仍在名字那一行', (tester) async {
    await pump(tester, minimumWindowSize.width - DesktopSidebar.railWidth - 24);
    expect(cut(tester), isFalse);
    final name = tester.getRect(find.text(kRowName));
    expect(tester.getRect(date).top, greaterThan(tester.getRect(sync).bottom - 1));
    expect(tester.getRect(sync).center.dy, closeTo(name.center.dy, 16));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('够宽：名字、用量、三颗键在同一行', (tester) async {
    await pump(tester, 1000);
    expect(cut(tester), isFalse);
    expect(tester.getRect(date).overlaps(tester.getRect(sync).inflate(900)), isTrue);
    expect(tester.getRect(date).left, greaterThan(tester.getRect(find.text(kRowName)).right));
  }, variant: TargetPlatformVariant.desktop());
}
