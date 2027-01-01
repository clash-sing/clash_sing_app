import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_root.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/recording_vpn_bloc.dart';
import '../../../helpers/tv_mode_helper.dart';

/// 按住确认键：一次按下只做一次动作。按住期间界面换了状态、焦点换了地方，
/// 系统的连发不能落到新的状态、新的焦点上。
///
/// 根部和 App 的装配一样：[TvRoot] 在 MaterialApp 的 builder 里。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  /// 会触发确认的键：前三个由部件自己的快捷键接，后两个只有 App 默认的快捷键接
  final confirmKeys = <String, LogicalKeyboardKey>{
    'select': LogicalKeyboardKey.select,
    'enter': LogicalKeyboardKey.enter,
    'space': LogicalKeyboardKey.space,
    'numpadEnter': LogicalKeyboardKey.numpadEnter,
    'gameButtonA': LogicalKeyboardKey.gameButtonA,
  };

  Future<void> frames(WidgetTester tester, [int count = 10]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> hold(WidgetTester tester, LogicalKeyboardKey key, {int times = 5}) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyRepeatEvent(key);
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<RecordingVpnBloc> pumpTv(WidgetTester tester, Widget home, {bool root = true}) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpn = RecordingVpnBloc();
    addTearDown(vpn.close);
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    final items = SubscriptionItemCubit();
    addTearDown(items.close);
    final groups = GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items);
    addTearDown(groups.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
          BlocProvider<GroupCubit>.value(value: groups),
        ],
        child: MaterialApp(
          theme: lightTheme,
          builder: (context, child) => root ? TvRoot(child: child!) : child!,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: home,
        ),
      ),
    );
    await frames(tester);
    return vpn;
  }

  group('主屏的电源键', () {
    setUp(() {
      final notification = notificationPermissionChecker;
      final localNetwork = localNetworkPermissionChecker;
      notificationPermissionChecker = (_) async => true;
      localNetworkPermissionChecker = (_) async => true;
      addTearDown(() {
        notificationPermissionChecker = notification;
        localNetworkPermissionChecker = localNetwork;
      });
    });

    int starts(RecordingVpnBloc vpn) => vpn.events.whereType<VpnStartRequested>().length;
    int stops(RecordingVpnBloc vpn) => vpn.events.whereType<VpnStopRequested>().length;

    Future<RecordingVpnBloc> pumpHome(WidgetTester tester, ProxyState state) async {
      final vpn = await pumpTv(tester, const TvFocusScope(activeKey: 0, child: HomePage()));
      vpn.push(VpnState(proxyState: state));
      await frames(tester);
      expect(Focus.of(tester.element(find.byKey(const ValueKey('tv-power-button')))).hasFocus, isTrue);
      return vpn;
    }

    for (final MapEntry(key: name, value: key) in confirmKeys.entries) {
      testWidgets('按住 $name 到连上为止：只连接，不接着断开；松开再按才断开', (tester) async {
        final vpn = await pumpHome(tester, const ProxyStopped());
        await tester.sendKeyDownEvent(key);
        await frames(tester, 2);
        expect(starts(vpn), 1);
        vpn.push(const VpnState(proxyState: ProxyStarting()));
        await hold(tester, key);
        vpn.push(const VpnState(proxyState: ProxyStarted()));
        await frames(tester, 2);
        await hold(tester, key);
        expect(stops(vpn), 0, reason: '按住不放时连发落到了已连接的电源键上');
        expect(starts(vpn), 1);

        await tester.sendKeyUpEvent(key);
        await tester.sendKeyEvent(key);
        await frames(tester, 2);
        expect(stops(vpn), 1);
      });

      testWidgets('按住 $name 到断开为止：只断开，不接着连接；松开再按才连接', (tester) async {
        final vpn = await pumpHome(tester, const ProxyStarted());
        await tester.sendKeyDownEvent(key);
        await frames(tester, 2);
        expect(stops(vpn), 1);
        vpn.push(const VpnState(proxyState: ProxyStopping()));
        await hold(tester, key);
        vpn.push(const VpnState(proxyState: ProxyStopped()));
        await frames(tester, 2);
        await hold(tester, key);
        expect(starts(vpn), 0, reason: '按住不放时连发落到了未连接的电源键上');
        expect(stops(vpn), 1);

        await tester.sendKeyUpEvent(key);
        await tester.sendKeyEvent(key);
        await frames(tester, 2);
        expect(starts(vpn), 1);
        // 假内核不会有反应：等「连接中」的上限过去，不把它留给下一条
        await tester.pump(const Duration(seconds: 16));
      });
    }
  });

  /// 一颗打开对话框的按钮；对话框里拿到焦点的是 [inside]
  Widget opener(Widget Function(BuildContext context) inside) => Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => TvListItem(
              autofocus: true,
              title: const Text('打开'),
              onActivate: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(content: SizedBox(width: 300, child: inside(context))),
              ),
            ),
          ),
        ),
      );

  for (final MapEntry(key: name, value: key) in confirmKeys.entries) {
    testWidgets('按住 $name 打开对话框：对话框里拿到焦点的一行不被连发按下；松开再按才算', (tester) async {
      var pressed = 0;
      await pumpTv(
        tester,
        opener((_) => TvListItem(autofocus: true, title: const Text('一行'), onActivate: () => pressed++)),
      );
      await tester.sendKeyDownEvent(key);
      await frames(tester);
      expect(find.text('一行'), findsOneWidget);
      await hold(tester, key);
      expect(pressed, 0, reason: '连发按下了对话框里的一行');
      await tester.sendKeyUpEvent(key);
      await tester.sendKeyEvent(key);
      await frames(tester, 2);
      expect(pressed, 1);
    });

    testWidgets('按住 $name 打开对话框：对话框里普通的按钮不被连发按下，对话框不关', (tester) async {
      await pumpTv(
        tester,
        opener((context) => TextButton(autofocus: true, onPressed: () => Navigator.pop(context), child: const Text('取消'))),
      );
      await tester.sendKeyDownEvent(key);
      await frames(tester);
      await hold(tester, key);
      await frames(tester);
      expect(find.text('取消'), findsOneWidget, reason: '连发按下了对话框里的按钮');
      await tester.sendKeyUpEvent(key);
      await tester.sendKeyEvent(key);
      await frames(tester);
      expect(find.text('取消'), findsNothing);
    });
  }

  /// 竖排的几行，数每一行按下了几次
  Widget rows(List<int> pressed) => Scaffold(
        body: Column(
          children: [
            for (var i = 0; i < pressed.length; i++)
              TvListItem(key: ValueKey('row-$i'), autofocus: i == 0, title: Text('第 $i 行'), onActivate: () => pressed[i]++),
          ],
        ),
      );

  testWidgets('按住方向键照常一路移动焦点', (tester) async {
    final pressed = List.filled(4, 0);
    await pumpTv(tester, rows(pressed));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await hold(tester, LogicalKeyboardKey.arrowDown, times: 2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(pressed, [0, 0, 0, 1]);
  });

  testWidgets('TvRoot 拆掉以后，确认键的连发恢复原样（别的形态不受影响）', (tester) async {
    final pressed = List.filled(1, 0);
    await pumpTv(tester, rows(pressed));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await hold(tester, LogicalKeyboardKey.select, times: 3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    expect(pressed, [1], reason: '挂着 TvRoot 时一次按下只算一次');

    await tester.pumpWidget(const SizedBox());
    await pumpTv(tester, rows(pressed), root: false);
    pressed[0] = 0;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await hold(tester, LogicalKeyboardKey.select, times: 3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    expect(pressed, [4]);
  });
}
