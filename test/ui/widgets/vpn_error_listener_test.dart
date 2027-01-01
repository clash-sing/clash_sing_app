import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart' show desktopHomeShowsFailure;
import 'package:clash_sing_app/src/ui/home/tv/home_page_tv.dart' show tvHomeShowsFailure;
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/vpn_error_listener.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// VpnErrorListener 的监听语义：
/// 1. 异常停止且 errMessage 非空 → 弹原始错误文案（规则集下载失败翻译为本地化提示）；
/// 2. 正常停止（errMessage 为 null）→ 不弹；
/// 3. 监听器挂载前已存在的错误 → 不补弹（BlocListener 不重放当前状态）。
void main() {
  late FakeFlutterSingBox fake;
  late VpnBloc bloc;

  setUp(() {
    fake = FakeFlutterSingBox();
    bloc = VpnBloc(singBox: fake);
    addTearDown(() async {
      await bloc.close();
      await fake.dispose();
    });
  });

  Future<void> initBloc(WidgetTester tester) async {
    bloc.add(const VpnInitRequested());
    // testWidgets 运行在 fake async 区，用 runAsync 让 bloc 事件真正被处理
    await tester.runAsync(() => pumpEventQueue());
  }

  Future<void> pumpListener(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: VpnErrorListener(
          child: MaterialApp(
            // 与生产一致：SnackBarUtil 通过全局 key 找 ScaffoldMessenger
            scaffoldMessengerKey: scaffoldMessengerKey,
            localizationsDelegates: [
              S.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: S.supportedLocales,
            locale: const Locale('zh'),
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('异常停止弹出原始错误文案', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    expect(bloc.state.proxyState, isA<ProxyStarted>());

    fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsOneWidget);
    // 其它错误写「连接失败：」加原因
    expect(find.text('连接失败：内核启动失败'), findsOneWidget);
  });

  testWidgets('桌面端窗口收在托盘里时连接失败：不弹。那时不出帧，提示条会等到窗口打开才出现，可能早已连上', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      var visible = false;
      trayWindowVisible = () => visible;
      addTearDown(() => trayWindowVisible = windowOnScreen);
      await initBloc(tester);
      await pumpListener(tester);
      Future<void> fail(String reason) async {
        fake.proxyStateController.add(const ProxyStarted());
        await tester.runAsync(() => pumpEventQueue());
        fake.proxyStateController.add(ProxyStopped(errMessage: reason));
        await tester.runAsync(() => pumpEventQueue());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await fail('内核启动失败');
      expect(find.byType(SnackBar), findsNothing);
      visible = true;
      await fail('端口被占用');
      expect(find.text('连接失败：端口被占用'), findsOneWidget);

      // 别的命令出错（这里是断开失败）只有提示条会说，收着时也要弹
      visible = false;
      scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.throwOnStop = true;
      bloc.add(const VpnStopRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('stopVpn failed'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('桌面端主页露在外面时连接失败：不弹，主页已经写着原因；别的命令出错照弹', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      trayWindowVisible = () => true;
      desktopHomeShowsFailure.value = true;
      addTearDown(() {
        trayWindowVisible = windowOnScreen;
        desktopHomeShowsFailure.value = false;
      });
      await initBloc(tester);
      await pumpListener(tester);
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsNothing);

      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.throwOnStop = true;
      bloc.add(const VpnStopRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('stopVpn failed'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('桌面端主页上开着对话框时连接失败：照弹，主页的原因被压暗、盖住', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      trayWindowVisible = () => true;
      desktopHomeShowsFailure.value = true;
      addTearDown(() {
        trayWindowVisible = windowOnScreen;
        desktopHomeShowsFailure.value = false;
      });
      await initBloc(tester);
      await pumpListener(tester);
      unawaited(showDesktopDialog<void>(tester.element(find.byType(Scaffold)), builder: (_) => const Text('对话框')));
      await tester.pumpAndSettle();
      expect(find.text('对话框'), findsOneWidget);
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(DesktopDialogRoute.open.value, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('连接失败的提示条不写英文原文：连不上系统服务、启动内核时出错、端口被占用', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);
    const exited = 'start failed: sing-box exited: exit status 1; recent output: FATAL[0000] ';
    for (final (raw, shown) in [
      ('DioException [connection error]: The connection errored: refused', '连不上系统服务。请重试，有提示时按提示安装或启动。'),
      ('${exited}start service: Access is denied.', '启动内核时出错，全部原因在日志里。'),
      ('${exited}decode config: EOF', '连接失败：订阅的配置有问题，先更新订阅，还不行就联系服务商'),
      ('${exited}listen tcp 127.0.0.1:7890: bind: address already in use', '本机的端口 7890 被别的程序占用了：关掉占用它的程序再连接。'),
    ]) {
      fake.proxyStateController.add(const ProxyStarting());
      await tester.runAsync(() => pumpEventQueue());
      fake.proxyStateController.add(ProxyStopped(errMessage: raw));
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(shown), findsOneWidget, reason: raw);
    }
  });

  testWidgets('已连接时一条命令出错（这里是断开失败）：连接没有断，不写「连接失败」，只写原因', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    expect(bloc.state.proxyState, isA<ProxyStarted>());

    fake.throwOnStop = true;
    bloc.add(const VpnStopRequested());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(bloc.state.failure, isNull);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('连接失败'), findsNothing);
    expect(find.textContaining('stopVpn failed'), findsOneWidget);
  });

  testWidgets('连接失败过以后停着，又来一条别的命令的错（这里是断开失败）：只写原因，不带「连接失败」', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(bloc.state.failure, isNotNull, reason: '前提：记着一次连接失败');

    fake.throwOnStop = true;
    bloc.add(const VpnStopRequested());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(bloc.state.failure, isNotNull, reason: '失败记录还留着（页头靠它）');
    expect(find.textContaining('stopVpn failed'), findsOneWidget);
    expect(find.textContaining('连接失败：Bad state'), findsNothing);
    expect(find.textContaining('连接失败：stopVpn'), findsNothing);
  });

  testWidgets('连着两次启动都失败：第二次照样写「连接失败：」', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);
    fake.throwOnStart = true;
    for (var i = 0; i < 2; i++) {
      bloc.add(const VpnStartRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('连接失败：'), findsOneWidget, reason: '第 ${i + 1} 次');
      scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
      await tester.pump();
      // error 是一次性的：中间来一次别的状态更新把它清掉
      bloc.add(const VpnFailureCleared());
      await tester.runAsync(() => pumpEventQueue());
    }
  });

  testWidgets('规则集下载失败弹出本地化提示（state 保留原文）', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();

    const raw =
        'start or reload service: start router: (initialize rule-set[1]: '
        'initial rule-set: geoip-cn: Get '
        '"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geoip@rule-set/geoip-cn.srs": '
        '(dial wlan0 (16): dial tcp: connection refused)';
    fake.proxyStateController.add(const ProxyStopped(errMessage: raw));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('首次连接需要下载分流规则，下载失败，请检查网络后重试'), findsOneWidget);
    expect(find.textContaining('initial rule-set'), findsNothing);
    expect(bloc.state.error, raw);
  });

  testWidgets('生效配置读不出来（当前订阅的配置文件不在）：弹本地化提示，不出现内核原文', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    const raw =
        'start failed: sing-box exited: exit status 1; recent output: '
        r'FATAL[0000] read config at C:\Users\example\AppData\Local\com.clashsing\clash_sing_app\using_config.json: '
        r'open C:\Users\example\AppData\Local\com.clashsing\clash_sing_app\using_config.json: '
        'The system cannot find the file specified.';
    fake.proxyStateController.add(const ProxyStopped(errMessage: raw));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('读不到当前订阅的配置文件，请更新这个订阅或换一个订阅'), findsOneWidget);
    expect(find.textContaining('read config at'), findsNothing);
  });

  testWidgets('拒绝 VPN 授权弹出本地化提示，不出现 PlatformException 原文', (tester) async {
    final denying = _PermissionDeniedSingBox();
    final deniedBloc = VpnBloc(singBox: denying);
    addTearDown(() async {
      await deniedBloc.close();
      await denying.dispose();
    });
    deniedBloc.add(const VpnInitRequested());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pumpWidget(
      BlocProvider.value(
        value: deniedBloc,
        child: VpnErrorListener(
          child: MaterialApp(
            scaffoldMessengerKey: scaffoldMessengerKey,
            localizationsDelegates: [
              S.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: S.supportedLocales,
            locale: const Locale('zh'),
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      ),
    );
    await tester.pump();

    deniedBloc.add(const VpnStartRequested());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('没有 VPN 权限，无法连接。请再点一次连接，并在系统弹窗里选择允许。'), findsOneWidget);
    expect(find.textContaining('PlatformException'), findsNothing);
  });

  testWidgets('正常停止不弹出提示', (tester) async {
    await initBloc(tester);
    await pumpListener(tester);

    fake.proxyStateController.add(const ProxyStarted());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();

    fake.proxyStateController.add(const ProxyStopped());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(bloc.state.proxyState, isA<ProxyStopped>());
    expect(bloc.state.error, isNull);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('挂载前已存在的错误不补弹', (tester) async {
    await initBloc(tester);
    fake.proxyStateController.add(const ProxyStopped(errMessage: '上次启动失败'));
    await tester.runAsync(() => pumpEventQueue());
    expect(bloc.state.error, '上次启动失败');

    await pumpListener(tester);

    expect(find.byType(SnackBar), findsNothing);
  });

  Future<void> denyPermission(WidgetTester tester) async {
    await initBloc(tester);
    await pumpListener(tester);
    fake.startError = Exception('PlatformException(VPN_PERMISSION_DENIED, denied, null, null)');
    bloc.add(const VpnStartRequested());
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('没给 VPN 权限，手机形态、电源键上方那一行显示得出来：不弹提示条（它正好盖住那一行，同一件事说两遍）', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    powerHintCanShowFailure.value = true;
    addTearDown(() => powerHintCanShowFailure.value = false);
    await denyPermission(tester);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('没有 VPN 权限'), findsNothing);
  });

  testWidgets('没给 VPN 权限，手机形态、但那一行显示不出来（不在主页、被内容盖住）：照旧弹提示条，不能什么都不说', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    powerHintCanShowFailure.value = false;
    await denyPermission(tester);
    expect(find.textContaining('没有 VPN 权限'), findsOneWidget);
  });

  testWidgets('没给 VPN 权限，宽屏（桌面、TV 没有电源键上方那一行）：照旧弹提示条', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    powerHintCanShowFailure.value = true;
    addTearDown(() => powerHintCanShowFailure.value = false);
    await denyPermission(tester);
    expect(find.textContaining('没有 VPN 权限'), findsOneWidget);
  });

  List<String> captureAnnouncements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
      message,
    ) async {
      final data = (message as Map)['data'] as Map?;
      if (data?['message'] case final String text) said.add(text);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null),
    );
    return said;
  }

  // 手机主页电源键上方那一行写得出原因的连接失败，提示条正好盖住它、写的又是同一句，不再弹
  group('连接失败、认得出原因，手机形态', () {
    const badConfig = 'start failed: create service: decode config: EOF';

    Future<List<String>> failWith(WidgetTester tester, String error, {required bool hintShows}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      powerHintCanShowFailure.value = hintShows;
      addTearDown(() => powerHintCanShowFailure.value = false);
      final said = captureAnnouncements(tester);
      await initBloc(tester);
      await pumpListener(tester);
      fake.startError = Exception(error);
      bloc.add(const VpnStartRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(bloc.state.failure, isNotNull, reason: '前提：记成了一次连接失败');
      return said;
    }

    testWidgets('电源键上方写得出来：不弹提示条，读屏播报一次原因', (tester) async {
      final said = await failWith(tester, badConfig, hintShows: true);
      expect(find.byType(SnackBar), findsNothing);
      expect(said, hasLength(1));
      expect(said.single, contains('订阅的配置有问题'));
    });

    testWidgets('那一行显示不出来（不在主页、被内容盖住）：照弹', (tester) async {
      final said = await failWith(tester, badConfig, hintShows: false);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(said, isEmpty);
    });

    testWidgets('认不出原因（那一行只写「再点一次重试」）：照弹，写原文', (tester) async {
      await failWith(tester, 'something odd happened', hintShows: true);
      expect(find.textContaining('something odd happened'), findsOneWidget);
    });
  });

  // 电视上主屏露在外面时，电源键下面写得出原因的连接失败（没给 VPN 权限、规则集下载失败）不再弹
  // 一条一样的提示条，读屏播报一次；写不出原因的（别的连接失败）、不在主屏上时（在订阅页、设置页
  // 换订阅或改设置引起的重载失败）和别的命令出错照弹
  group('电视上', () {
    setUp(() async {
      await setTvMode(true);
      tvHomeShowsFailure.value = true;
    });
    tearDown(() async {
      tvHomeShowsFailure.value = false;
      await resetTvMode();
    });

    testWidgets('连接时没给 VPN 权限：不弹提示条，读屏播报一次原因和怎么办', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 540);
      addTearDown(tester.view.reset);
      final said = captureAnnouncements(tester);
      await denyPermission(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(said, hasLength(1));
      expect(said.single, contains('VPN'));
    });

    testWidgets('连接时规则集下载失败：不弹提示条，读屏播报一次', (tester) async {
      final said = captureAnnouncements(tester);
      await initBloc(tester);
      await pumpListener(tester);
      fake.startError = Exception('start router: initialize rule-set[1]: initial rule-set: geoip-cn: Get "https://example.com/geoip-cn.srs": dial tcp: connection refused');
      bloc.add(const VpnStartRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(bloc.state.failure, isNotNull, reason: '前提：记成了一次连接失败');
      expect(find.byType(SnackBar), findsNothing);
      expect(said, hasLength(1));
    });

    testWidgets('不在主屏上（子页里换订阅、改设置引起重载）时规则集下载失败：照弹', (tester) async {
      tvHomeShowsFailure.value = false;
      final said = captureAnnouncements(tester);
      await initBloc(tester);
      await pumpListener(tester);
      fake.startError = Exception('start router: initialize rule-set[1]: initial rule-set: geoip-cn: Get "https://example.com/geoip-cn.srs": dial tcp: connection refused');
      bloc.add(const VpnStartRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(said, isEmpty);
    });

    testWidgets('别的原因连接失败（主屏只写「连接失败」，写不出原因）：照弹，写原因', (tester) async {
      await initBloc(tester);
      await pumpListener(tester);
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('连接失败：内核启动失败'), findsOneWidget);
    });

    testWidgets('别的命令出错（这里是断开失败）：照弹', (tester) async {
      await initBloc(tester);
      await pumpListener(tester);
      fake.proxyStateController.add(const ProxyStarted());
      await tester.runAsync(() => pumpEventQueue());
      fake.throwOnStop = true;
      bloc.add(const VpnStopRequested());
      await tester.runAsync(() => pumpEventQueue());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('stopVpn failed'), findsOneWidget);
    });
  });
}

/// 启动时模拟 Android 插件在用户拒绝 VPN 授权后的报错。
class _PermissionDeniedSingBox extends FakeFlutterSingBox {
  @override
  Future<void> startVpn() async {
    throw PlatformException(code: 'VPN_PERMISSION_DENIED', message: '用户拒绝了VPN权限');
  }
}
