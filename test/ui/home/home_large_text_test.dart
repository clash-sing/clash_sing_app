import 'dart:io';

import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/subscription_row_harness.dart';
import 'desktop_home_rig.dart';

/// 系统字号调大时手机主页和订阅页的几处读数。用真的字体量：测试字体每个字都是方的，放不放得下和真机不一样。
void main() {
  setUpAll(() async {
    // 订阅那一块的测试用默认主题，字体叫 Roboto：注册成同一份
    for (final family in ['RobotoFlex', 'Roboto']) {
      final loader = FontLoader(family);
      for (final weight in [400, 500, 600, 700, 800]) {
        loader.addFont(
          Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())),
        );
      }
      await loader.load();
    }
  });
  setUp(SettingsStorage.mockInit);

  // 十五个字符，IPv4 最长的写法。文档保留网段里没有这么长的，用运营商内部的保留网段（100.64.0.0/10）
  const address = '100.126.200.200';
  final up = find.textContaining('↑ 0.2', findRichText: true);
  final ip = find.textContaining(address, findRichText: true);

  Future<DesktopHomeRig> pump(
    WidgetTester tester, {
    required double scale,
    bool connected = true,
    List<String> nodes = const ['node-a', 'node-b'],
    double width = 340,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1400);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(
      nodes: nodes,
      ipLoader: () async => IpModel(ip: address, version: IpVersion.ipv4, countryCode: 'HK'),
    );
    addTearDown(rig.dispose);
    if (connected) {
      rig.vpn.push(
        connectedState().copyWith(
          clientStatus: ClientStatus(
            memory: 1,
            goroutines: 1,
            connectionsIn: 1,
            connectionsOut: 1,
            trafficAvailable: true,
            uplink: 234906,
            downlink: 3355443,
            uplinkTotal: 1,
            downlinkTotal: 1,
          ),
        ),
      );
    }
    await tester.pumpWidget(rig.page(phone: true, textScale: scale));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return rig;
  }

  /// 画在屏幕上的行高（算上整体缩小）。
  double shownHeight(WidgetTester tester, Finder text) => tester.getRect(text).height;

  /// 这段字有没有被截断。
  bool cut(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(text).didExceedMaxLines;

  for (final scale in [1.15, 1.3, 1.5, 1.8, 2.0]) {
    testWidgets('系统字号 $scale 倍：网速不比 1 倍时小', (tester) async {
      await pump(tester, scale: 1);
      final normal = shownHeight(tester, up);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, scale: scale);
      expect(shownHeight(tester, up), greaterThanOrEqualTo(normal - 0.01));
    });
  }

  for (final scale in [1.3, 1.5, 1.8, 2.0]) {
    testWidgets('系统字号 $scale 倍：出口 IP 写全，网速在它下面单独一行，跟着字号放大', (tester) async {
      await pump(tester, scale: scale);
      expect(cut(tester, ip), isFalse, reason: '地址被截断了');
      final chip = tester.getRect(find.byKey(const ValueKey('exit-ip-chip')));
      final speed = tester.getRect(up);
      expect(speed.top, greaterThanOrEqualTo(chip.bottom - 0.01));
      expect(speed.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('subscription-tile'))).top));
      expect(speed.height, greaterThan(11 * scale), reason: '网速没有跟着字号放大');
    });
  }

  testWidgets('系统字号 1 倍：出口 IP 和网速仍在同一行', (tester) async {
    await pump(tester, scale: 1);
    final strip = tester.getRect(find.byKey(const ValueKey('home-strip')));
    expect(strip.height, 48);
    expect(strip.contains(tester.getCenter(up)), isTrue);
    expect(find.text('出口 IP '), findsOneWidget);
  });

  testWidgets('大字号、没有连接：不为网速留一行空的', (tester) async {
    await pump(tester, scale: 2, connected: false);
    expect(tester.getSize(find.byKey(const ValueKey('home-strip'))).height, 48);
  });

  testWidgets('大字号：代理组那一块里的组名、个数和节点名可以折行，不截断', (tester) async {
    const name = '示例节点 香港 01 | IEPL 专线';
    await pump(tester, scale: 2, nodes: const [name, 'node-b']);
    final tile = find.byKey(const ValueKey('group-tile'));
    expect(find.descendant(of: tile, matching: find.textContaining('IEPL', findRichText: true)), findsWidgets);
    for (final text in tester.widgetList<RichText>(find.descendant(of: tile, matching: find.byType(RichText)))) {
      final box = tester.renderObject<RenderParagraph>(find.byWidget(text));
      expect(box.didExceedMaxLines, isFalse, reason: '「${text.text.toPlainText()}」被截断了');
    }
  });

  testWidgets('大字号：订阅页的「上次更新」可以折行，日期和时刻都写全', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 800);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSubscriptionRow(
      tester,
      entry: ProfileEntry(
        id: 0,
        userOrder: 0,
        name: kRowName,
        url: 'https://example.com/sub',
        outboundsCount: 33,
        lastUpdated: DateTime(2026, 3, 5, 20, 30),
      ),
    );
    final tail = find.textContaining('2026-03-05 20:30', findRichText: true);
    expect(cut(tester, tail), isFalse);
    expect(tester.takeException(), isNull);
  });
}
