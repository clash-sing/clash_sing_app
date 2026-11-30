import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';

/// 连接请求有几个入口（侧栏、主页、托盘、快捷键），都走 requestConnect。
/// 前置检查里取消以后换一个入口再连：检查走完时看的是最近一次发起它的入口还在不在。
void main() {
  late RecordingVpnBloc vpn;
  late Completer<void> gate;
  late int gateCalls;
  late DateTime now;
  final contexts = <String, BuildContext>{};

  setUp(() {
    vpn = RecordingVpnBloc();
    gateCalls = 0;
    now = DateTime(2000);
    contexts.clear();
    connectClock = () => now;
    freshGate = () {
      gateCalls++;
      return gate.future;
    };
  });

  tearDown(() async {
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
    await vpn.close();
  });

  /// 画面上有哪几个入口。每个入口记下自己的 context。
  ///
  /// 前置检查的那个 Future 在这里建：要建在用例自己的时间里，放行以后用例才等得到它。
  Widget host(List<String> entries, {bool first = false}) {
    if (first) gate = Completer<void>();
    return BlocProvider<VpnBloc>.value(
      value: vpn,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            for (final name in entries)
              Builder(
                key: ValueKey(name),
                builder: (context) {
                  contexts[name] = context;
                  return Text(name);
                },
              ),
          ],
        ),
      ),
    );
  }

  /// 放行前置检查，等这一次请求收尾。
  Future<void> release(WidgetTester tester) async {
    gate.complete();
    await tester.pump();
    await tester.pump();
    // 发出请求后最多等三秒看内核有没有反应
    await tester.pump(const Duration(seconds: 4));
  }

  Iterable<VpnStartRequested> starts() => vpn.events.whereType<VpnStartRequested>();

  testWidgets('入口 A 发起、取消，A 卸载以后入口 B 再连：检查走完发出一次启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      expect(gateCalls, 1);
      now = now.add(const Duration(seconds: 1));
      requestCancelConnect(contexts['a']!);
      expect(connectPreparing.value, isFalse);
      await tester.pumpWidget(host(['b']));
      expect(contexts['a']!.mounted, isFalse);
      unawaited(requestConnect(contexts['b']!));
      expect(connectPreparing.value, isTrue);
      await release(tester);
      expect(gateCalls, 1);
      expect(starts(), hasLength(1), reason: '换了入口重连：最近发起的入口还在，检查走完应发出一次启动请求');
      expect(connectPreparing.value, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('入口 A 发起、取消，A 卸载以后没有人再连：检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      requestCancelConnect(contexts['a']!);
      await tester.pumpWidget(host(['b']));
      await release(tester);
      expect(starts(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('没有取消过、发起的入口卸载了、没有人接手：检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      await tester.pumpWidget(host(['b']));
      await release(tester);
      expect(starts(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('入口 A 发起、取消，入口 B 再连，随后 B 也卸载了：检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      requestCancelConnect(contexts['a']!);
      unawaited(requestConnect(contexts['b']!));
      await tester.pumpWidget(host(['a']));
      await release(tester);
      expect(starts(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('入口 A 发起、取消，A 还在、入口 B 再连：只发一次启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      requestCancelConnect(contexts['a']!);
      unawaited(requestConnect(contexts['b']!));
      await release(tester);
      expect(starts(), hasLength(1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：用的是调用方自己的 context，它卸载了就不发', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(host(['a', 'b'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      expect(connectPreparing.value, isFalse);
      await tester.pumpWidget(host(['b']));
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(starts(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：入口还在，检查走完发出启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(host(['a'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(starts(), hasLength(1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('连接前置检查：先通知权限、再本地网络权限，拒绝也发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final originalNotification = notificationPermissionChecker;
    final originalLocalNetwork = localNetworkPermissionChecker;
    final calls = <String>[];
    notificationPermissionChecker = (context) async {
      calls.add('notification');
      return true;
    };
    localNetworkPermissionChecker = (context) async {
      calls.add('localNetwork');
      return false;
    };
    addTearDown(() {
      notificationPermissionChecker = originalNotification;
      localNetworkPermissionChecker = originalLocalNetwork;
    });
    try {
      await tester.pumpWidget(host(['a'], first: true));
      unawaited(requestConnect(contexts['a']!));
      await tester.pump();
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(calls, ['notification', 'localNetwork'], reason: '两个权限都申请完才发启动请求');
      expect(starts(), hasLength(1), reason: '权限被拒是 best-effort，不阻断启动');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
