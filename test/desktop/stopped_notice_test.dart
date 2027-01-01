import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/stopped_notice.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopHomeRequest;
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/recording_vpn_bloc.dart';

class _NoSubscriptions extends SubscriptionItemCubit {
  @override
  Future<void> ensureLoaded(int profileId) async {}
}

const _started = VpnState(proxyState: ProxyStarted());
const _starting = VpnState(proxyState: ProxyStarting());
const _stopping = VpnState(proxyState: ProxyStopping());
const _stopped = VpnState();
const _failed = VpnState(proxyState: ProxyStopped(errMessage: 'x'), failure: VpnErrorKind.other);

/// Windows：连着时内核或服务意外停下、窗口又不在前台，发一条系统通知。
void main() {
  late RecordingVpnBloc vpn;
  late ProfileCubit profile;
  late GroupCubit groups;
  final calls = <MethodCall>[];
  const channel = MethodChannel(stoppedNoticeChannel);

  setUp(() {
    vpn = RecordingVpnBloc();
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    groups = GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: _NoSubscriptions());
    traySync = (m, {required onPower, required onMode, required onNode}) {};
    windowInFront = () => false;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    traySync = TrayService.instance.sync;
    windowInFront = windowIsInFront;
    await groups.close();
    await profile.close();
    await vpn.close();
  });

  /// 依次经过 [states]，返回通知那边收到的动作。
  Future<List<String>> run(
    WidgetTester tester,
    List<VpnState> states, {
    TargetPlatform platform = TargetPlatform.windows,
    Locale locale = const Locale('zh'),
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      vpn.push(const VpnState(error: 'reset'));
      calls.clear();
      await tester.pumpWidget(
        MultiBlocProvider(
          key: UniqueKey(),
          providers: [
            BlocProvider<VpnBloc>.value(value: vpn),
            BlocProvider<ProfileCubit>.value(value: profile),
            BlocProvider<GroupCubit>.value(value: groups),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            home: const TrayBinding(child: SizedBox()),
          ),
        ),
      );
      await tester.pump();
      for (final state in states) {
        vpn.push(state);
        await tester.pump();
        await tester.pump();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    return [for (final call in calls) call.method];
  }

  testWidgets('连着时意外停下：发一条；重新连上以后收掉', (tester) async {
    expect(await run(tester, [_starting, _started, _failed]), ['show']);
    expect(calls.single.arguments, {
      'title': '代理已断开',
      'body': '连接意外停止，现在没有走代理。点这里打开 App。',
    });
    expect(await run(tester, [_started, _failed, _starting, _started]), ['show', 'hide']);
  });

  testWidgets('重新连接（换订阅、后台更新）没有成功：也发', (tester) async {
    expect(await run(tester, [_started, _starting, _failed]), ['show']);
  });

  testWidgets('同一次停止只发一条：之后再连又失败，不再发', (tester) async {
    expect(await run(tester, [_started, _failed, _starting, _failed]), ['show']);
  });

  testWidgets('不发：从来没有连上过、用户自己断开、断开时报错、重新连接成功、连接中取消', (tester) async {
    const stopError = VpnState(proxyState: ProxyStopped(errMessage: 'x'));
    expect(await run(tester, [_starting, _failed]), isEmpty);
    expect(await run(tester, [_started, _stopping, _stopped]), isEmpty);
    expect(await run(tester, [_started, _stopping, stopError]), isEmpty);
    expect(await run(tester, [_started, _starting, _started]), isEmpty);
    expect(await run(tester, [_started, _starting, _stopping, stopError, _stopped]), isEmpty);
  });

  testWidgets('窗口在前台不发，主页写着；别的平台不发', (tester) async {
    windowInFront = () => true;
    expect(await run(tester, [_started, _failed]), isEmpty);
    windowInFront = () => false;
    expect(await run(tester, [_started, _failed], platform: TargetPlatform.macOS), isEmpty);
    expect(await run(tester, [_started, _failed], platform: TargetPlatform.android), isEmpty);
  });

  testWidgets('点通知：打开窗口，切到主页', (tester) async {
    await run(tester, [_started, _failed]);
    final before = desktopHomeRequest.value;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      stoppedNoticeChannel,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('open')),
      (_) {},
    );
    await tester.pump();
    expect(desktopHomeRequest.value, before + 1);
  });

  testWidgets('跟着界面语言', (tester) async {
    await run(tester, [_started, _failed], locale: const Locale('en'));
    expect((calls.single.arguments as Map)['title'], 'Proxy disconnected');
  });
}
