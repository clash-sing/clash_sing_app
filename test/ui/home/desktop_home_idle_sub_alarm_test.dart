import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、没连接：订阅快用完、快到期、已经到期或用完时，最下面一行的订阅名后面
/// 跟一段红字，写法和已连接时状态带里的一样；平时只写订阅名。
void main() {
  setUp(SettingsStorage.mockInit);

  const gb = 1024 * 1024 * 1024;
  const alarm = ValueKey('home-idle-sub-alarm');

  int inDays(int days) => DateTime.now().add(Duration(days: days)).millisecondsSinceEpoch ~/ 1000;

  SubscriptionItemEntry entry({String name = '示例订阅', int used = 30 * gb, int? expireAt}) => SubscriptionItemEntry(
    profile: ProfileEntry(
      id: 1,
      userOrder: 0,
      name: name,
      url: 'https://example.com/sub',
      totalBytes: 100 * gb,
      downloadBytes: used,
      uploadBytes: 0,
      expireAt: expireAt ?? inDays(30),
    ),
    singBox: homeFixture(),
    syncStatus: SyncStatus.success,
  );

  Future<void> open(WidgetTester tester, SubscriptionItemEntry entry, {double width = 1000}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(entry: entry);
    addTearDown(rig.dispose);
    rig.vpn.push(const VpnState());
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
  }

  Future<void> onDesktop(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Text alarmText(WidgetTester tester) => tester.widget<Text>(find.byKey(alarm));

  testWidgets('流量和到期都还多：最下面一行只写订阅名，没有红字', (tester) async {
    await onDesktop(() async {
      await open(tester, entry());
      expect(find.byKey(alarm), findsNothing);
      expect(find.textContaining('剩余'), findsNothing);
      expect(find.textContaining('到期'), findsNothing);
    });
  });

  testWidgets('流量快用完：订阅名后面写「剩余 5 GB」，红色', (tester) async {
    await onDesktop(() async {
      await open(tester, entry(used: 95 * gb));
      expect(alarmText(tester).data, '剩余 5 GB');
      expect(alarmText(tester).style?.color, AppTone.of(tester.element(find.byKey(alarm))).bad);
      final name = tester.getRect(
        find.descendant(of: find.byKey(const ValueKey('home-idle')), matching: find.text('示例订阅')),
      );
      expect(tester.getRect(find.byKey(alarm)).left, greaterThan(name.right));
    });
  });

  testWidgets('快到期：写「2 天后到期」；流量还多时不写流量', (tester) async {
    await onDesktop(() async {
      await open(tester, entry(expireAt: inDays(2)));
      expect(alarmText(tester).data, '2 天后到期');
    });
  });

  testWidgets('已到期、流量也用完：两段都写，中间隔一个点', (tester) async {
    await onDesktop(() async {
      await open(tester, entry(used: 100 * gb, expireAt: inDays(-3)));
      expect(alarmText(tester).data, '流量已用完 · 已到期');
    });
  });

  testWidgets('窗口窄、订阅名长：红字不截断，放不下时换行；整行不溢出', (tester) async {
    await onDesktop(() async {
      await open(
        tester,
        entry(name: '示例订阅 example.com 的一条很长很长很长很长很长很长的名字', used: 100 * gb, expireAt: inDays(-3)),
        width: 494,
      );
      expect(tester.takeException(), isNull);
      final paragraph = tester.renderObject<RenderParagraph>(find.byKey(alarm));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(alarmText(tester).overflow, isNot(TextOverflow.ellipsis));
      expect(tester.getRect(find.byKey(alarm)).right, lessThanOrEqualTo(494));
    });
  });
}
