import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：订阅那一行、出口地址被截断时，鼠标停上去能看到全文。
void main() {
  setUp(SettingsStorage.mockInit);

  const longName = '示例订阅 example.com 的一条很长很长很长很长很长很长很长很长很长很长很长很长很长的名字';
  const longIp = '2001:db8:85a3:8d3:1319:8a2e:370:7348';

  SubscriptionItemEntry entry() => SubscriptionItemEntry(
    profile: ProfileEntry(
      id: 1,
      userOrder: 0,
      name: longName,
      url: 'https://example.com/sub',
      totalBytes: 100 * 1024 * 1024 * 1024,
      downloadBytes: 30 * 1024 * 1024 * 1024,
      uploadBytes: 0,
      expireAt: DateTime.now().add(const Duration(days: 10)).millisecondsSinceEpoch ~/ 1000,
    ),
    singBox: homeFixture(),
    syncStatus: SyncStatus.success,
  );

  Future<void> open(WidgetTester tester, double width, VpnState state) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(
      entry: entry(),
      ipLoader: () async => IpModel(ip: longIp, version: IpVersion.ipv6, countryCode: 'TH'),
    );
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
  }

  /// 鼠标移到 [target] 上，返回它外面那一层提示的内容。
  Future<String> hoverTip(WidgetTester tester, Finder target) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(target));
    await tester.pump();
    final tip = tester.widget<Tooltip>(find.ancestor(of: target, matching: find.byType(Tooltip)).first);
    return tip.message ?? '';
  }

  testWidgets('没连接、订阅名被截断：停在名字上看到全名', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 700, const VpnState());
      final name = find.descendant(of: find.byKey(const ValueKey('home-idle')), matching: find.text(longName));
      expect(name, findsOneWidget);
      expect(await hoverTip(tester, name), longName);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('已连接、订阅那一行被截断：停在名字上看到整句（名字 · 剩余 · 到期）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 900, connectedState());
      final name = find.byKey(const ValueKey('home-sub-name'));
      expect(name, findsOneWidget);
      final message = await hoverTip(tester, name);
      final parts = message.split(' · ');
      expect(parts, hasLength(3), reason: '整句应是「名字 · 剩余 · 到期」，实际是「$message」');
      expect(parts[0], longName);
      expect(parts[1], contains('剩余'));
      expect(parts[2], contains('到期'));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('出口是很长的 IPv6 地址、胶囊放不下：停在地址上看到完整地址', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 700, connectedState());
      final ip = find.descendant(of: find.byKey(const ValueKey('home-strip')), matching: find.textContaining(longIp));
      expect(ip, findsOneWidget);
      expect(await hoverTip(tester, ip), endsWith(longIp));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
