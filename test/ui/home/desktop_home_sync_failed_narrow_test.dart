import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、当前订阅上一次更新失败：窗口窄、订阅名长、出口是很长的 IPv6 地址时，
/// 那一行不溢出，先截断的是订阅名，「重试」看得见、点得到。
void main() {
  setUp(SettingsStorage.mockInit);

  const longName = '示例订阅 example.com 的一条很长很长很长很长很长很长的名字';
  const retry = ValueKey('home-sub-retry');

  SubscriptionItemEntry failedEntry() => SubscriptionItemEntry(
    profile: ProfileEntry(id: 1, userOrder: 0, name: longName, url: 'https://example.com/sub'),
    singBox: homeFixture(),
    syncStatus: SyncStatus.error,
    failure: SyncFailure.timeout,
  );

  Future<DesktopHomeRig> open(WidgetTester tester, double width, VpnState state) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(
      entry: failedEntry(),
      ipLoader: () async =>
          IpModel(ip: '2001:db8:85a3:8d3:1319:8a2e:370:7348', version: IpVersion.ipv6, countryCode: 'TH'),
    );
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return rig;
  }

  for (final width in [494.0, 640.0, 1000.0]) {
    testWidgets('没连接的版式、内容宽 $width：那一行不溢出，「重试」在出口那一段的左边，点得到', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width, const VpnState());
        expect(tester.takeException(), isNull, reason: '订阅更新失败的那一行不应溢出（内容宽 $width）');
        final idle = find.byKey(const ValueKey('home-idle'));
        final button = find.descendant(of: idle, matching: find.byKey(retry));
        final exit = tester.getRect(find.text('${S.of(tester.element(idle)).exitIpShort}  '));
        final rect = tester.getRect(button);
        expect(rect.right, lessThanOrEqualTo(exit.left), reason: '「重试」不应被出口那一段压住（内容宽 $width）');
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        // 先截断的是订阅名：它在「重试」的左边，最宽 180
        final name = tester.getRect(find.descendant(of: idle, matching: find.text(longName)));
        expect(name.width, lessThanOrEqualTo(180));
        expect(name.right, lessThanOrEqualTo(rect.left));
        if (width >= 1000) expect(name.width, 180);
        // 出口那一段整个在窗口里
        expect(tester.getRect(find.byKey(const ValueKey('home-strip'))).right, lessThanOrEqualTo(width));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('已连接的版式、内容宽 $width：订阅更新失败的那一行不溢出，「重试」在窗口里', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width, connectedState());
        expect(tester.takeException(), isNull);
        final line = find.byKey(const ValueKey('home-sub-failed'));
        expect(line, findsOneWidget);
        final rect = tester.getRect(find.descendant(of: line, matching: find.byKey(retry)));
        expect(rect.left, greaterThanOrEqualTo(0));
        // 右边是「断开」，下面是网速：都不压到
        expect(rect.right, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('home-disconnect'))).left));
        expect(rect.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('home-speed'))).top));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('没连接的版式、窗口够宽、名字不长：名字写得全，不截断', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(700, 700);
      addTearDown(tester.view.reset);
      final rig = DesktopHomeRig(
        entry: SubscriptionItemEntry(
          profile: ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
          singBox: homeFixture(),
          syncStatus: SyncStatus.error,
          failure: SyncFailure.timeout,
        ),
      );
      addTearDown(rig.dispose);
      await tester.pumpWidget(rig.page());
      await tester.pumpAndSettle();
      final idle = find.byKey(const ValueKey('home-idle'));
      final name = find.descendant(of: idle, matching: find.text('示例订阅'));
      expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
      // 名字靠左、按自己的宽度排，失败那一行紧跟在后面（隔 8，再是 13 宽的图标和 4 的空）
      final nameRect = tester.getRect(name);
      expect(nameRect.left, 24);
      final note = tester.getRect(find.descendant(of: idle, matching: find.textContaining('订阅上次更新失败')));
      expect(note.left - nameRect.right, closeTo(25, 0.5));
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
