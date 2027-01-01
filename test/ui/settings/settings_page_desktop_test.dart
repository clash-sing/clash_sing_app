import 'dart:io' as io;
import 'dart:math' as math;

import 'package:clash_sing_app/src/theme/design_scale.dart' show kDesktopTextScale;
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart' show CsSwitch;
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 鼠标操作的平台上的设置页：全部设置排成一页，一栏；端口、User-Agent、测试 URL 在行里直接改。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
  final both = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  late _Global global;
  late _Vpn vpn;
  late SettingsCubit settings;

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CsSettingsStorage().mixedPort = 7890;
  });
  tearDown(sl.reset);

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(664, 668),
    Locale locale = const Locale('zh'),
    double textScale = 1,
    bool connected = false,
    String agent = 'default-UA',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    vpn = _Vpn(connected: connected);
    addTearDown(vpn.close);
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 0);
    addTearDown(profile.close);
    global = _Global(vpn, agent: agent);
    addTearDown(global.close);
    settings = SettingsCubit();
    addTearDown(settings.close);
    sl.registerSingleton<VpnBloc>(vpn);
    sl.registerSingleton<ProfileCubit>(profile);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<GlobalSettingsCubit>.value(value: global),
          BlocProvider<SettingsCubit>.value(value: settings),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const DesktopShellScope(child: SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  final port = key('settings-port'), ua = key('settings-user-agent'), url = key('settings-test-url');
  Finder frameOf(Finder field) => find.ancestor(of: field, matching: find.byType(FieldFrame));
  String textOf(WidgetTester tester, Finder field) => tester.widget<TextField>(field).controller!.text;
  final tone = AppTone.resolve(Brightness.light, connected: false);
  Color? colorOf(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;

  group('一页放下全部设置', () {
    testWidgets('没有「全局设置」这一层：端口、User-Agent、测试 URL 都在这一页里，多宽都一样', (tester) async {
      await open(tester, size: const Size(664, 1400));
      for (final width in [460.0, 664.0, 1480.0]) {
        tester.view.physicalSize = Size(width, 1400);
        await tester.pumpAndSettle();
        expect(find.text('全局设置'), findsNothing, reason: '$width');
        for (final field in [port, ua, url]) {
          expect(field, findsOneWidget, reason: '$width');
        }
      }
    }, variant: windows);

    testWidgets('Windows：最上面是「连接」，代理模式是第一行；组的顺序固定', (tester) async {
      await open(tester, size: const Size(664, 1400));
      final order = ['连接', '代理模式', '系统代理端口', '订阅的默认值（单个订阅可以另设）', '外观与语言', '桌面', '日志', '关于'];
      final tops = [for (final t in order) tester.getTopLeft(find.text(t)).dy];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(find.text('开机自启'), findsOneWidget);
      expect(find.text('退出时保持代理开启'), findsOneWidget);
    }, variant: windows);

    for (final (locale, site, help, page) in [
      (const Locale('zh'), '官网', '使用帮助', 'https://clashsing.com/docs/help/'),
      (const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '官網', '使用說明', 'https://clashsing.com/docs/help/'),
      (const Locale('en'), 'Official website', 'Help', 'https://clashsing.com/en/docs/help/'),
    ]) {
      testWidgets('「关于」里「官网」的下一行是「$help」，打开 $page', (tester) async {
        final opened = <String>[];
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
          if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
          return true;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
        await open(tester, size: const Size(664, 1600), locale: locale);
        final step = tester.getCenter(find.text(help)).dy - tester.getCenter(find.text(site)).dy;
        expect(step, inInclusiveRange(40, 70), reason: '紧挨在官网下面');
        await tester.tap(find.text(help));
        await tester.pumpAndSettle();
        expect(opened, [page]);
      }, variant: windows);
    }

    testWidgets('macOS：有「连接」「本地代理端口」「开机自启」「退出时保持代理开启」；没有代理模式、系统代理端口', (tester) async {
      await open(tester, size: const Size(664, 1400));
      for (final t in ['代理模式', '系统代理端口']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      expect(find.text('连接'), findsOneWidget);
      expect(find.text('本地代理端口'), findsOneWidget);
      expect(find.text('开机自启'), findsOneWidget);
      expect(port, findsOneWidget);
      expect(ua, findsOneWidget);
      expect(find.text('退出时保持代理开启'), findsOneWidget);
      // macOS 上常驻的图标在菜单栏，不叫托盘
      expect(find.text('关闭时最小化到菜单栏'), findsOneWidget);
      expect(find.text('关闭时最小化到托盘'), findsNothing);
    }, variant: macOS);

    testWidgets('macOS：设置页上不提 Windows', (tester) async {
      await open(tester, size: const Size(664, 1400));
      expect(find.textContaining('Windows', findRichText: true), findsNothing);
      expect(find.text('登录系统时自动启动'), findsOneWidget);
    }, variant: macOS);

    bool autoStartShown(WidgetTester tester) => tester
        .widget<CsSwitch>(
          find.descendant(
            of: find.ancestor(of: find.text('开机自启'), matching: find.byType(ListTile)),
            matching: find.byType(CsSwitch),
          ),
        )
        .value;

    // 桥接只在 macOS 主机上真的发出去，别的主机上跑不了
    testWidgets('macOS：在系统设置里改了登录项，回到窗口时开关跟着变', (tester) async {
      const channel = MethodChannel('com.clashsing.desktop');
      var on = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => on);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await AutoStartService.instance.refresh();
      await open(tester, size: const Size(664, 1400));
      expect(autoStartShown(tester), isTrue);
      on = false;
      await AutoStartService.instance.refresh();
      await tester.pumpAndSettle();
      expect(autoStartShown(tester), isFalse);
    }, variant: macOS, skip: !io.Platform.isMacOS);

    testWidgets('macOS：打开自启、系统不让：开关仍是关，写去哪里允许；关掉自启不写', (tester) async {
      const channel = MethodChannel('com.clashsing.desktop');
      var throws = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async {
        if (throws) throw PlatformException(code: 'AUTO_START_FAILED');
        return false;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await AutoStartService.instance.refresh();
      await open(tester, size: const Size(664, 1400));
      const hint = '开机自启没有打开\n请到「系统设置 › 通用 › 登录项」里允许';
      for (throws in [false, true]) {
        await tester.tap(find.text('开机自启'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(hint), findsOneWidget, reason: '系统报错：$throws');
        expect(autoStartShown(tester), isFalse, reason: '系统报错：$throws');
        // 要照着去另一个 App 里找，留的时间比一般的提示长
        await tester.pump(const Duration(milliseconds: 7500));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(hint), findsOneWidget);
        // 8 秒到了就收起
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text(hint), findsNothing, reason: '系统报错：$throws');
      }
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => call.method == 'getAutoStartEnabled');
      await AutoStartService.instance.refresh();
      await tester.pumpAndSettle();
      await tester.tap(find.text('开机自启'));
      await tester.pumpAndSettle();
      expect(AutoStartService.instance.isEnabled, isFalse);
      expect(find.text(hint), findsNothing);
    }, variant: macOS, skip: !io.Platform.isMacOS);

    testWidgets('Windows：写「关闭时最小化到托盘」', (tester) async {
      await open(tester, size: const Size(664, 1400));
      expect(find.text('关闭时最小化到托盘'), findsOneWidget);
    }, variant: windows);

    testWidgets('窗口宽：分成左右两栏，顶上对齐；左栏连接、订阅的默认值、外观与语言，右栏桌面、日志、关于；滚动条在窗口边上', (tester) async {
      await open(tester, size: const Size(1480, 780));
      final left = tester.getTopLeft(find.text('连接'));
      final right = tester.getTopLeft(find.text('桌面'));
      expect(right.dy, left.dy);
      expect(right.dx, greaterThan(left.dx + 600));
      for (final t in ['订阅的默认值（单个订阅可以另设）', '外观与语言']) {
        expect(tester.getTopLeft(find.text(t)).dx, left.dx, reason: t);
      }
      for (final t in ['日志', '关于']) {
        expect(tester.getTopLeft(find.text(t)).dx, right.dx, reason: t);
      }
      // 组名、行里的字在同一条竖线上（在卡片里面，比页面标题往里）
      expect(left.dx, greaterThan(tester.getTopLeft(find.text('设置')).dx));
      expect(tester.getTopLeft(find.text('应用主题')).dx, left.dx);
      expect(tester.getRect(key('settings-list')).width, 1480);
    }, variant: windows);

    testWidgets('窗口不够宽（放不下两栏、每栏 520）：仍是一栏，最宽 760，靠侧栏', (tester) async {
      await open(tester, size: const Size(1080, 1400));
      expect(tester.getTopLeft(find.text('桌面')).dx, tester.getTopLeft(find.text('外观与语言')).dx);
      final row = tester.getRect(find.ancestor(of: find.text('应用主题'), matching: find.byType(ListTile)));
      expect(row.width, 760);
      expect(row.left, lessThan(40));
    }, variant: both);

    testWidgets('User-Agent 和测试 URL 各有一句说明', (tester) async {
      await open(tester);
      expect(find.text('下载订阅时用它说明自己是哪种客户端'), findsOneWidget);
      expect(find.text('测节点延迟时访问的网址'), findsOneWidget);
    }, variant: both);

    testWidgets('侧栏里已经有的（附加规则、日志）这里不再放一个入口；sing-box 只有一行', (tester) async {
      await open(tester, size: const Size(664, 1400));
      expect(find.text('附加规则'), findsNothing);
      expect(find.text('代理日志'), findsNothing);
      expect(find.text('代码仓库'), findsNothing);
      expect(find.textContaining('sing-box'), findsOneWidget);
      expect(find.text('项目主页'), findsOneWidget);
      expect(find.text('检查更新'), findsOneWidget);
    }, variant: both);

    for (final locale in const [Locale('zh'), Locale('en')]) {
      testWidgets('最小的窗口、1.5 倍字号（$locale）：不溢出', (tester) async {
        await open(tester, size: const Size(460, 560), textScale: 1.5, locale: locale);
        final scrollable = find.descendant(of: key('settings-list'), matching: find.byType(Scrollable)).first;
        for (var i = 0; i < 12; i++) {
          await tester.drag(scrollable, const Offset(0, -240));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      }, variant: both);
    }
  });

  group('代理模式', () {
    testWidgets('点一行就出菜单，每一项后面写它管哪些程序；选了马上换，下面的说明跟着换', (tester) async {
      await open(tester);
      expect(find.text('接管整台电脑的流量'), findsOneWidget);
      await tester.tap(find.text('代理模式'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNWidgets(2));
      expect(find.text('只管浏览器等遵守系统设置的程序'), findsOneWidget);
      await tester.tap(find.text('系统代理'));
      await tester.pumpAndSettle();
      expect(global.modes, [ProxyMode.systemProxy]);
      expect(find.text('接管整台电脑的流量'), findsNothing);
      expect(find.text('只管浏览器等遵守系统设置的程序'), findsOneWidget);
    }, variant: windows);

    testWidgets('选的还是现在这个：什么都不做（不会让已连接的内核重载）', (tester) async {
      await open(tester, connected: true);
      await tester.tap(find.text('代理模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuItem).first);
      await tester.pumpAndSettle();
      expect(global.modes, isEmpty);
    }, variant: windows);

    testWidgets('很宽的窗口里，菜单的右边和这一栏的右边对齐', (tester) async {
      await open(tester, size: const Size(1480, 780));
      final row = tester.getRect(find.ancestor(of: find.text('代理模式'), matching: find.byType(ListTile)));
      await tester.tap(find.text('代理模式'));
      await tester.pumpAndSettle();
      final item = tester.getRect(find.byWidgetPredicate((w) => w is PopupMenuItem).first);
      expect(item.right, closeTo(row.right, 2));
    }, variant: windows);
  });

  group('系统代理端口', () {
    testWidgets('在行里改，按回车保存，出现一下「已保存」，焦点留在框里', (tester) async {
      await open(tester);
      expect(textOf(tester, port), '7890');
      await tester.enterText(port, '8080');
      expect(global.ports, isEmpty, reason: '还没改完，不保存');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 300));
      expect(global.ports, [8080]);
      expect(find.text('已保存'), findsOneWidget);
      expect(tester.widget<TextField>(port).focusNode!.hasFocus, isTrue);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('已保存'), findsNothing);
    }, variant: windows);

    testWidgets('点到别处也保存', (tester) async {
      await open(tester);
      await tester.enterText(port, '8080');
      await tester.pumpAndSettle();
      await tester.tap(find.text('设置'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(global.ports, [8080]);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: windows);

    for (final bad in ['80', '70000', '']) {
      testWidgets('填的不能用（「$bad」）：红框加原因，不保存，填的字还在；接着改就收起来', (tester) async {
        await open(tester);
        await tester.enterText(port, bad);
        expect(tester.widget<FieldFrame>(frameOf(port)).error, isFalse, reason: '还在输，不报错');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        const reason = '填 1024 到 65535 之间的数';
        expect(colorOf(tester, reason), tone.bad);
        expect(tester.widget<FieldFrame>(frameOf(port)).error, isTrue);
        expect(textOf(tester, port), bad);
        expect(global.ports, isEmpty);
        await tester.enterText(port, '1080');
        await tester.pumpAndSettle();
        expect(find.text(reason), findsNothing);
        expect(tester.widget<FieldFrame>(frameOf(port)).error, isFalse);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(global.ports, [1080]);
      }, variant: windows);
    }

    testWidgets('只收数字，最多 5 位', (tester) async {
      await open(tester);
      await tester.enterText(port, '1234567');
      expect(textOf(tester, port), '12345');
      await tester.enterText(port, '80a8');
      expect(textOf(tester, port), '808');
    }, variant: windows);

    testWidgets('按 Esc 回到原来的值，报错也收起来', (tester) async {
      await open(tester);
      await tester.enterText(port, '80');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(textOf(tester, port), '7890');
      expect(tester.widget<FieldFrame>(frameOf(port)).error, isFalse);
      expect(global.ports, isEmpty);
    }, variant: windows);

    testWidgets('已连接、内核实际用的是另一个端口：写出来；没连接时不写上一次的', (tester) async {
      CsSettingsStorage().effectiveMixedPort = 8899;
      await open(tester, connected: true);
      expect(find.text('现在实际用的是 8899'), findsOneWidget);
      vpn.set(const ProxyStopped());
      await tester.pumpAndSettle();
      expect(find.text('现在实际用的是 8899'), findsNothing);
    }, variant: windows);

    testWidgets('已连接、用的就是填的那个：没有这一句', (tester) async {
      CsSettingsStorage().effectiveMixedPort = 7890;
      await open(tester, connected: true);
      expect(find.textContaining('现在实际用的是'), findsNothing);
    }, variant: both);

    testWidgets('macOS：修改本地代理端口按回车保存，已连接且实际端口回退时展示实际端口', (tester) async {
      CsSettingsStorage().effectiveMixedPort = 8899;
      await open(tester, connected: true);
      expect(find.text('本地代理端口'), findsOneWidget);
      expect(find.text('现在实际用的是 8899'), findsOneWidget);
      await tester.enterText(port, '8080');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 300));
      expect(global.ports, [8080]);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: macOS);
  });

  group('订阅的默认值', () {
    testWidgets('空着时灰字写出默认值；改了点到别处就保存；清空就回到默认', (tester) async {
      await open(tester);
      expect(tester.widget<TextField>(ua).decoration!.hintText, 'default-UA');
      await tester.enterText(ua, ' my-agent ');
      await tester.enterText(url, 'https://example.com/204');
      await tester.pump(const Duration(milliseconds: 300));
      expect(global.agents, ['my-agent'], reason: '焦点走了就保存，去掉两头的空格');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(global.urls, ['https://example.com/204']);
      await tester.enterText(ua, '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(global.agents, ['my-agent', '']);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: both);

    testWidgets('空着、窗口窄写不全默认值：鼠标停在框上看得到全文；填了自己的值就不出', (tester) async {
      const long = 'sing-box/1.12.4 mihomo/1.19.0 example-client/1.0.0';
      await open(tester, agent: long, size: const Size(560, 668));
      expect(tester.widget<TextField>(ua).decoration!.hintText, long);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(ua));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(long), findsNWidgets(2), reason: '框里的灰字一份，提示一份');
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text(long), findsOneWidget);
      // 填了自己的值：灰字不显示，也不出默认值的提示
      await tester.enterText(ua, 'my-agent');
      await mouse.moveTo(tester.getCenter(ua));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Tooltip && w.message == long), findsNothing);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: windows);

    testWidgets('空着、窗口窄写不全默认值：用 Tab 走进框里也看得到全文', (tester) async {
      const long = 'sing-box/1.12.4 mihomo/1.19.0 example-client/1.0.0';
      await open(tester, agent: long, size: const Size(560, 668));
      final focus = tester.widget<TextField>(ua).focusNode!;
      for (var i = 0; i < 8 && !focus.hasFocus; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(focus.hasFocus, isTrue, reason: 'Tab 走不到 User-Agent 框');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byWidgetPredicate((w) => w is Tooltip && w.message == long), findsOneWidget);
      expect(find.text(long), findsNWidgets(2), reason: '框里的灰字一份，提示一份');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: windows);

    testWidgets('写不全默认值的框：鼠标停着点进去打字，焦点不丢、字接着往里打', (tester) async {
      const long = 'sing-box/1.12.4 mihomo/1.19.0 example-client/1.0.0';
      await open(tester, agent: long, size: const Size(560, 668));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(ua));
      await tester.pump();
      await tester.tap(ua);
      await tester.pump();
      final field = find.descendant(of: ua, matching: find.byType(EditableText));
      final focus = tester.widget<EditableText>(field).focusNode;
      expect(focus.hasFocus, isTrue);
      final before = tester.state<EditableTextState>(field);
      // 打第一个字：框不再空着，默认值的提示不出了
      await tester.enterText(ua, 'm');
      await tester.pump();
      expect(focus.hasFocus, isTrue, reason: '打字时焦点不能丢');
      expect(identical(tester.state<EditableTextState>(field), before), isTrue, reason: '输入框不能被换掉：换掉会断开输入法，正在组的字丢掉');
      expect(global.agents, isEmpty, reason: '焦点没走，不保存');
      await tester.enterText(ua, 'my');
      await tester.pump();
      expect(tester.widget<EditableText>(field).controller.text, 'my');
      expect(focus.hasFocus, isTrue);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }, variant: windows);

    testWidgets('窗口拖宽拖窄：输了一半的字还在', (tester) async {
      await open(tester);
      await tester.enterText(ua, 'half');
      for (final width in [1480.0, 460.0, 664.0]) {
        tester.view.physicalSize = Size(width, 668);
        await tester.pumpAndSettle();
        expect(textOf(tester, ua), 'half', reason: '$width');
      }
      expect(global.agents, isEmpty);
    }, variant: both);

    testWidgets('「允许不安全连接」开着时说明换成报警红的一句', (tester) async {
      await open(tester);
      await tester.ensureVisible(find.text('允许不安全连接'));
      await tester.tap(find.text('允许不安全连接'));
      await tester.pumpAndSettle();
      expect(SettingsStorage().allowInsecureConnections, isTrue);
      expect(colorOf(tester, '已开启：所有订阅下载时不校验证书'), tone.bad);
    }, variant: both);
  });

  group('一组一张卡片', () {
    final cards = key('settings-card');
    Finder rowsIn(Finder card) => find.descendant(of: card, matching: find.byType(ListTile));

    /// 一行最右边那个控件（输入框、开关、图标）的右边缘。
    // 图标的框里，图形右边空着的一截（按 24 的画布算）
    final blanks = {CsIcons.expandMore: 6, CsIcons.chevronRight: 8, CsIcons.refresh: 4, CsIcons.openInNew: 3};
    double controlRight(WidgetTester tester, Finder row) {
      Iterable<double> rights(Type type) => find
          .descendant(of: row, matching: find.byType(type))
          .evaluate()
          .map((e) {
            final box = tester.getRect(find.byElementPredicate((x) => x == e));
            final blank = e.widget is Icon ? blanks[(e.widget as Icon).icon] ?? 0 : 0;
            return box.right - box.width * blank / 24;
          });
      final all = [...rights(FieldFrame), ...rights(CsSwitch), ...rights(Icon)];
      expect(all, isNotEmpty);
      return all.reduce(math.max);
    }

    testWidgets('每组一块卡片，一栏最宽 760，两栏之间空 24；组名在卡片上方，和卡片里的字对齐', (tester) async {
      await open(tester, size: const Size(1700, 1400));
      expect(cards, findsNWidgets(6));
      final lefts = <double>{};
      for (final card in cards.evaluate()) {
        final rect = tester.getRect(find.byElementPredicate((e) => e == card));
        expect(rect.width, 760);
        lefts.add(rect.left);
      }
      expect(lefts, {14, 14 + 760 + 24});
      final first = tester.getRect(cards.first);
      final title = tester.getRect(find.text('连接'));
      expect(title.bottom, lessThanOrEqualTo(first.top - 4));
      expect(title.left, tester.getTopLeft(find.text('代理模式')).dx);
      expect(tester.getTopLeft(find.text('代理模式')).dx, first.left + 16);
    }, variant: windows);

    testWidgets('同一组的各行：右边的控件（下拉、输入框、开关、图标）右边缘对齐在卡片的内边距处', (tester) async {
      await open(tester, size: const Size(1480, 2000));
      expect(cards, findsNWidgets(6));
      for (final card in cards.evaluate()) {
        final cardFinder = find.byElementPredicate((e) => e == card);
        final right = tester.getRect(cardFinder).right - 16;
        for (final row in rowsIn(cardFinder).evaluate()) {
          final rowFinder = find.byElementPredicate((e) => e == row);
          final name = tester.widget<Text>(find.descendant(of: rowFinder, matching: find.byType(Text)).first).data;
          expect(controlRight(tester, rowFinder), closeTo(right, 0.51), reason: '$name');
        }
      }
      // User-Agent 和测试 URL 的框一样宽，端口可以窄
      expect(tester.getSize(frameOf(ua)).width, tester.getSize(frameOf(url)).width);
    }, variant: windows);

    testWidgets('行高统一：只有名字的行和带一行说明的行一样高，名字和说明在行里垂直居中', (tester) async {
      await open(tester, size: const Size(1480, 2000));
      final rows = find.byType(ListTile);
      final heights = {for (final row in rows.evaluate()) tester.getSize(find.byElementPredicate((e) => e == row)).height};
      expect(heights, hasLength(1), reason: '$heights');
      Rect rowOf(String name) => tester.getRect(find.ancestor(of: find.text(name), matching: find.byType(ListTile)));
      // 只有名字：名字在正中
      final plain = rowOf('应用主题');
      expect(tester.getCenter(find.text('应用主题')).dy, closeTo(plain.center.dy, 1));
      // 名字加说明：两行一起在正中
      final noted = rowOf('User-Agent');
      final top = tester.getTopLeft(find.text('User-Agent')).dy - noted.top;
      final bottom = noted.bottom - tester.getBottomLeft(find.text('下载订阅时用它说明自己是哪种客户端')).dy;
      expect(top, closeTo(bottom, 1.5));
    }, variant: windows);

    testWidgets('行与行之间一条缩进到字的细线；第一行上面、最后一行下面没有线', (tester) async {
      await open(tester, size: const Size(1480, 2000));
      expect(cards, findsNWidgets(6));
      for (final card in cards.evaluate()) {
        final cardFinder = find.byElementPredicate((e) => e == card);
        final box = tester.getRect(cardFinder);
        final rows = rowsIn(cardFinder);
        final lines = find.descendant(of: cardFinder, matching: key('settings-line'));
        expect(lines, findsNWidgets(rows.evaluate().length - 1));
        for (final line in lines.evaluate()) {
          final rect = tester.getRect(find.byElementPredicate((e) => e == line));
          expect(rect.left, box.left + 16);
          expect(rect.right, box.right - 16);
          expect(rect.height, 1);
        }
        expect(tester.getRect(rows.first).top, box.top);
        expect(tester.getRect(rows.last).bottom, box.bottom);
      }
    }, variant: windows);

    testWidgets('卡片裁成圆角：鼠标停在第一行、最后一行时的底色不出卡片的角', (tester) async {
      await open(tester, size: const Size(1480, 2000));
      expect(cards, findsNWidgets(6));
      for (final card in tester.widgetList<Material>(cards)) {
        expect(card.clipBehavior, isNot(Clip.none));
        expect(card.borderRadius, isNotNull);
        expect(card.elevation, 0);
      }
    }, variant: windows);
  });

  group('尺寸表', () {
    Future<void> opened(WidgetTester tester, {Size size = const Size(624, 1600)}) async {
      await open(tester, size: size, textScale: kDesktopTextScale);
    }

    testWidgets('一行 57，输入框 36；标题的字 24，卡片 14', (tester) async {
      await opened(tester);
      expect(tester.getSize(find.byType(ListTile).first).height, 57);
      expect(tester.getSize(frameOf(port)).height, 36);
      expect(tester.getTopLeft(find.text('设置')).dx, 24);
      final card = tester.getRect(key('settings-card').first);
      expect(card.left, 14);
      expect(card.right, 624 - 14);
      final right = card.right - 16;
      expect(tester.getRect(frameOf(port)).right, right);
      expect(tester.getRect(find.byType(CsSwitch).first).right, right);
    }, variant: both);

    testWidgets('开关和侧栏的连接开关一样大', (tester) async {
      await opened(tester);
      final track = find.descendant(of: find.byType(CsSwitch).first, matching: find.byType(Container)).first;
      expect(tester.getSize(track), DesktopLook.toggle);
    }, variant: both);

    testWidgets('占位和填好的字：字号、字重、字距一样，只有颜色不同', (tester) async {
      await opened(tester);
      final field = tester.widget<TextField>(ua);
      expect(field.style, DesktopLook.fieldText(tone));
      expect(field.decoration!.hintStyle, DesktopLook.fieldHint(tone));
    }, variant: both);

    // 测试字体里一个拉丁字母有一个汉字宽：英文不再叠大字号
    for (final (locale, scale) in const [(Locale('zh'), 1.65), (Locale('en'), kDesktopTextScale)]) {
      testWidgets('窄窗口、大字号下「已保存」出现、消失时，名字和说明不折行、别的行不动（$locale）', (tester) async {
        await open(tester, size: const Size(448, 1600), textScale: scale, locale: locale);
        final l10n = S.of(tester.element(ua));
        List<Rect> places() => [
          for (final text in [l10n.userAgent, l10n.userAgentNote, l10n.testUrl, l10n.testUrlNote])
            tester.getRect(find.text(text)),
          tester.getRect(frameOf(ua)),
        ];
        final before = places();
        await tester.enterText(ua, 'example-agent');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(l10n.savedMark), findsOneWidget);
        expect(places(), before);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text(l10n.savedMark), findsNothing);
        expect(places(), before);
      }, variant: windows);
    }
  });

  testWidgets('检查更新：对话框出来时这一行已经不写「正在检查更新」了', (tester) async {
    final site = InterceptorsWrapper(
      onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9"}')),
    );
    DioClient().dio.interceptors.add(site);
    addTearDown(() => DioClient().dio.interceptors.remove(site));
    const plugin = MethodChannel('flutter_sing_box_method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, (_) async => '1.0.0');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, null));
    await open(tester, size: const Size(664, 1400));
    final l10n = S.of(tester.element(ua));
    await tester.tap(find.text(l10n.checkUpdate));
    await tester.pump();
    expect(find.text(l10n.checkingUpdate), findsOneWidget);
    // Dio 的拦截器链跑在真实的异步上
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text(l10n.updateAvailableTitle), findsOneWidget);
    expect(find.text(l10n.checkingUpdate), findsNothing);
    expect(find.text(l10n.checkUpdate), findsOneWidget);
  }, variant: both);

  testWidgets('行距：只有名字的一行至少 44 高；右边的图标 20', (tester) async {
    await open(tester, size: const Size(900, 1400));
    final row = find.ancestor(of: find.text('应用主题'), matching: find.byType(ListTile));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
    final icons = tester.widgetList<Icon>(find.descendant(of: row, matching: find.byType(Icon)));
    expect(icons, isNotEmpty);
    expect(icons.map((i) => i.size), everyElement(20));
  }, variant: windows);

  TextStyle? styleOf(WidgetTester tester, Finder text) => tester.renderObject<RenderParagraph>(text).text.style;

  testWidgets('字重：行名和右边的值是常规字重，说明 12 号；组名 13 号粗体、正文色（Windows 的中文字体只有常规和粗体两档）', (tester) async {
    await open(tester, size: const Size(900, 1400));
    for (final name in ['代理模式', '应用主题', '开机自启']) {
      expect(styleOf(tester, find.text(name))?.fontWeight, FontWeight.w400, reason: name);
    }
    expect(styleOf(tester, find.text('接管整台电脑的流量'))?.fontSize, 12);
    final group = styleOf(tester, find.text('外观与语言'));
    expect(group?.fontWeight, FontWeight.w700);
    expect(group?.fontSize, 13);
    expect(group?.color, tone.ink);
    final value = find.descendant(
      of: find.ancestor(of: find.text('应用主题'), matching: find.byType(ListTile)),
      matching: find.text('系统默认'),
    );
    expect(styleOf(tester, value)?.fontWeight, FontWeight.w400);
  }, variant: windows);

  testWidgets('一行里左边的名字和右边的值：同一个字体、同样的字距', (tester) async {
    await open(tester, locale: const Locale('en'));
    TextStyle drawn(String text) => tester.renderObject<RenderParagraph>(find.text(text).first).text.style!;
    final name = drawn('App theme'), value = drawn('System default');
    expect(value.fontFamily, name.fontFamily);
    expect(value.letterSpacing ?? 0, name.letterSpacing ?? 0);
  }, variant: both);

  testWidgets('应用主题：值写在右边，点了在原地出菜单', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.text('应用主题'));
    await tester.tap(find.text('应用主题'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.text('深色').last);
    await tester.pumpAndSettle();
    expect(settings.state.themeMode, ThemeMode.dark);
  }, variant: both);

  testWidgets('只用键盘：Tab 依次走代理模式、端口、User-Agent；在代理模式上按回车出菜单', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    for (final field in [port, ua]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue, reason: '$field');
    }
  }, variant: windows);

  // 放在最后：装上的真实字体对后面的用例也有效
  testWidgets('英文，默认窗口：User-Agent 的说明一行写得下', (tester) async {
    // 整段放在真实时间里：读字体的 Future 在假时间里建的话，等不到它完成
    await tester.runAsync(() async {
      final loader = FontLoader('RobotoFlex');
      for (final weight in [400, 500, 600, 700, 800]) {
        loader.addFont(
          Future.value(ByteData.sublistView(io.File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())),
        );
      }
      await loader.load();
    });
    await tester.pump();
    await open(tester, size: const Size(624, 1400), locale: const Locale('en'), textScale: kDesktopTextScale);
    final note = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.textContaining('which client'), matching: find.byType(RichText)),
    );
    expect(note.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: note.text.toPlainText().length)), hasLength(1));
  }, variant: windows);
}

class _Vpn extends VpnBloc {
  _Vpn({required bool connected}) : super(singBox: NoopFlutterSingBox()) {
    if (connected) set(const ProxyStarted());
  }

  // ignore: invalid_use_of_visible_for_testing_member
  void set(ProxyState proxy) => emit(state.copyWith(proxyState: proxy));
}

/// 只记下改了什么，不写盘、不合并配置。
class _Global extends GlobalSettingsCubit {
  _Global(VpnBloc vpn, {String agent = 'default-UA'}) : super(vpnBloc: vpn, defaultUserAgentLoader: () async => agent);

  final modes = <ProxyMode>[];
  final ports = <int>[];
  final agents = <String>[];
  final urls = <String>[];

  @override
  Future<void> updateProxyMode(ProxyMode mode) async {
    modes.add(mode);
    emit(state.copyWith(proxyMode: mode));
  }

  @override
  Future<void> updateMixedPort(int port) async {
    ports.add(port);
    emit(state.copyWith(mixedPort: port));
  }

  @override
  void updateUserAgent(String userAgent) {
    agents.add(userAgent);
    emit(state.copyWith(userAgent: userAgent));
  }

  @override
  Future<void> updateTestUrl(String testUrl) async {
    urls.add(testUrl);
    emit(state.copyWith(testUrl: testUrl));
  }
}
