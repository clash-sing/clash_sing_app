import 'dart:async';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：连接失败时中间那颗按钮跟着原因走。订阅的配置内核读不了时
/// 重试没有用，按钮是「更新订阅」，更新好了接着连接。别的原因（包括端口被占用）仍是「重试」。
void main() {
  setUp(SettingsStorage.mockInit);
  tearDown(() {
    DesktopLog.failureReason.value = null;
    freshGate = ensureSubscriptionFresh;
  });

  const button = ValueKey('home-idle-connect');
  const settings = ValueKey('home-idle-settings');
  const badConfig = 'decode config: outbounds[4].transport: unknown transport type: xhttp';
  const portInUse =
      'start inbound: start inbound/mixed[mixed]: listen tcp 127.0.0.1:7890: bind: address already in use';

  Future<DesktopHomeRig> open(
    WidgetTester tester, {
    VpnErrorKind kind = VpnErrorKind.other,
    String? detail,
    DesktopHomeRig? rig,
    bool settle = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(856, 640);
    addTearDown(tester.view.reset);
    freshGate = () async {};
    rig ??= DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(VpnState(failure: kind));
    DesktopLog.failureReason.value = detail;
    await tester.pump();
    await tester.pumpWidget(rig.page());
    // 有转圈时等不到停下
    settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 500));
    return rig;
  }

  String buttonText(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: find.byKey(button), matching: find.byType(Text))).data!;

  Future<void> onPlatform(TargetPlatform platform, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('订阅的配置内核读不了：按钮写「更新订阅」，点了更新当前订阅，更新好了接着连接', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(tester, detail: badConfig);
      expect(buttonText(tester), '更新订阅');
      expect(find.byKey(settings), findsNothing);
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump();
      expect(rig.syncCalls, [1]);
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('读不到当前订阅的配置文件：按钮写「更新订阅」，点了更新当前订阅，更新好了接着连接', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(tester, kind: VpnErrorKind.configMissing, detail: 'read config at using_config.json');
      expect(buttonText(tester), '更新订阅');
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump();
      expect(rig.syncCalls, [1]);
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });
  });

  // 读不到配置文件时，这个订阅在主页上的条目是加载失败的样子：没有 profile
  testWidgets('读不到当前订阅的配置文件：点「更新订阅」后，更新期间按钮转一圈、再点不会再更新，更新好了只连接一次', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(
        tester,
        kind: VpnErrorKind.configMissing,
        detail: 'read config at using_config.json',
        rig: DesktopHomeRig(entry: const SubscriptionItemEntry(syncStatus: SyncStatus.error)),
      );
      final done = Completer<bool>();
      rig.onSync = () => done.future;
      expect(buttonText(tester), '更新订阅');
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump();
      expect(rig.syncCalls, [1]);
      expect(find.descendant(of: find.byKey(button), matching: find.byType(CircularProgressIndicator)), findsOneWidget);
      await tester.tap(find.byKey(button), warnIfMissed: false);
      await tester.pump();
      expect(rig.syncCalls, [1]);
      done.complete(true);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      // 更新结束、条目不再是 loading：不再转圈
      expect(find.descendant(of: find.byKey(button), matching: find.byType(CircularProgressIndicator)), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('订阅的条目还在从文件读：按钮不转圈，点了照常更新', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(
        tester,
        detail: badConfig,
        rig: DesktopHomeRig(entry: const SubscriptionItemEntry(isLoading: true)),
      );
      expect(buttonText(tester), '更新订阅');
      expect(find.descendant(of: find.byKey(button), matching: find.byType(CircularProgressIndicator)), findsNothing);
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump();
      expect(rig.syncCalls, [1]);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('订阅的配置内核读不了、更新没成功：不去连接，按钮仍是「更新订阅」', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(tester, detail: badConfig);
      rig.onSync = () async => false;
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(rig.syncCalls, [1]);
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
      expect(buttonText(tester), '更新订阅');
    });
  });

  testWidgets('订阅正在更新时（例如自动更新）：「更新订阅」转一圈，不接点击', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      final rig = await open(
        tester,
        detail: badConfig,
        rig: DesktopHomeRig(
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
            singBox: homeFixture(),
            syncStatus: SyncStatus.loading,
          ),
        ),
        settle: false,
      );
      expect(find.descendant(of: find.byKey(button), matching: find.byType(CircularProgressIndicator)), findsOneWidget);
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(rig.syncCalls, isEmpty);
    });
  });

  // Windows 上连接前会自动换掉被占用的端口，改设置解决不了：各平台都只有「重试」
  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS]) {
    testWidgets('端口被占用（$platform）：按钮是「重试」，没有「去设置」', (tester) async {
      await onPlatform(platform, () async {
        final rig = await open(tester, detail: portInUse);
        expect(buttonText(tester), '重试');
        expect(find.byKey(settings), findsNothing);
        expect(find.text('去设置'), findsNothing);
        await tester.tap(find.byKey(button));
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
        await tester.pump(const Duration(seconds: 4));
      });
    });
  }

  testWidgets('别的原因（规则集下载失败、认不出的原文）：仍是「重试」，没有「去设置」', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      for (final (kind, detail) in [
        (VpnErrorKind.ruleSetDownload, 'initial rule-set: geosite-cn: Get "https://example.com/a.srs": EOF'),
        (VpnErrorKind.other, 'dial tcp: i/o timeout'),
        (VpnErrorKind.other, null),
      ]) {
        await open(tester, kind: kind, detail: detail);
        expect(buttonText(tester), '重试', reason: '$kind $detail');
        expect(find.byKey(settings), findsNothing, reason: '$kind $detail');
      }
    });
  });
}
