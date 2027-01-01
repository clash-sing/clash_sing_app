import 'dart:async';
import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/mobile/split_tunneling_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_flutter_sing_box.dart';

void main() {
  const channel = MethodChannel(appMethodChannel);

  setUp(() {
    CsSettingsStorage.mockInit();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getLauncherApps') {
        return [
          {'appName': '应用A', 'packageName': 'com.example.a', 'firstInstallTime': 1, 'isSystemApp': false},
          {'appName': '应用B', 'packageName': 'com.example.b', 'firstInstallTime': 2, 'isSystemApp': false},
        ];
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  final page = find.byType(SplitTunnelingPageMobile);
  final save = find.byKey(const ValueKey('save-split-tunneling'));

  Future<void> open(WidgetTester tester, {Locale locale = const Locale('zh'), Future<void> Function()? onReconnect}) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: locale,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const ValueKey('open-page'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BlocProvider(
                    create: (_) => SplitTunnelingCubit(),
                    child: SplitTunnelingPageMobile(onReconnect: onReconnect),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-page')));
    await tester.pumpAndSettle();
  }

  Future<void> pickMode(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  // 依据：插件 VPNService.kt 里白名单是空的时不调 addAllowedApplication，所有应用都走代理
  testWidgets('白名单里一个应用都没选：方式下面那行写「现在所有应用都走代理」；选了一个换回平常的说明', (tester) async {
    await open(tester);
    await pickMode(tester, '白名单');
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsOneWidget);
    expect(find.text('仅所选应用通过代理访问网络'), findsNothing);
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsNothing);
    expect(find.text('仅所选应用通过代理访问网络'), findsOneWidget);
    // 黑名单是空的：平常的说明
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    await pickMode(tester, '黑名单');
    expect(find.text('所选应用不通过代理访问网络'), findsOneWidget);
    expect(find.textContaining('还没有选应用'), findsNothing);
  });

  testWidgets('全选 / 清空是动作类胶囊（看得见的高 32、13 号 w700），可点的范围不小于 48', (tester) async {
    await open(tester);
    await pickMode(tester, '白名单');
    for (final label in ['全选', '清空']) {
      final capsule = find.ancestor(of: find.text(label), matching: find.byType(Capsule));
      expect(capsule, findsOneWidget, reason: label);
      expect(tester.widget<Text>(find.text(label)).style!.fontSize, 13, reason: label);
      expect(tester.getSize(capsule).height, greaterThanOrEqualTo(48), reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('说明和「已选 N、全选、清空」放得下时在同一行（390 宽、中文）', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    await open(tester);
    await pickMode(tester, '白名单');
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    final note = tester.getRect(find.text('仅所选应用通过代理访问网络'));
    final pill = tester.getRect(find.ancestor(of: find.text('全选'), matching: find.byType(Capsule)));
    expect(pill.left, greaterThanOrEqualTo(note.right));
    expect(pill.center.dy, moreOrLessEquals(note.center.dy, epsilon: 1));
  });

  group('英文、真实的 Roboto Flex（测试默认字体是方块，量不出真实宽度）', () {
    setUpAll(() async {
      final loader = FontLoader('RobotoFlex');
      for (final weight in [400, 500, 600, 700, 800]) {
        final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    });

    for (final (width, scale) in [(320.0, 1.0), (320.0, 1.3), (360.0, 1.3), (320.0, 2.0), (360.0, 2.0)]) {
      testWidgets('$width 宽、$scale 倍：说明放不下时独占一行，胶囊换到下一行；不溢出', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, locale: const Locale('en'));
        final en = lookupS(const Locale('en'));
        await tester.tap(find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text(en.whitelist)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final note = tester.getRect(find.text(en.whitelistNoneSelected));
        final pill = tester.getRect(find.ancestor(of: find.text(en.selectAllShown), matching: find.byType(Capsule)));
        // 说明要么和胶囊同一行并且不超过两行，要么独占一行（几乎占满整行宽）
        final sameRow = pill.left >= note.right - 0.5 && pill.center.dy < note.bottom && pill.center.dy > note.top;
        if (!sameRow) {
          expect(pill.top, greaterThanOrEqualTo(note.bottom - 0.5), reason: '胶囊没有换到说明下面');
          expect(note.width, greaterThan(width - 34 - 80), reason: '说明没有占满一行，宽 ${note.width}');
        }
        final lines = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(en.whitelistNoneSelected), matching: find.byType(RichText)),
        );
        final oneLine = lines.getMinIntrinsicHeight(double.infinity);
        if (sameRow) expect(note.height, lessThanOrEqualTo(oneLine * 2 + 1), reason: '同一行时说明超过两行');
        expect(pill.right, lessThanOrEqualTo(width), reason: '胶囊超出屏幕');
      });
    }
  });

  testWidgets('白名单里一个应用都没选就保存：不拦，直接保存并返回', (tester) async {
    await open(tester);
    await pickMode(tester, '白名单');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(find.text('放弃修改？'), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(CsSettingsStorage().getPerAppProxyMode(), SplitTunnelingMode.whitelist.value);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('列表滚下去以后换方式：回到最上面，那一种方式已选的应用看得见；勾选时停在原处', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getLauncherApps'
          ? [
              for (var i = 10; i < 60; i++)
                {'appName': '应用$i', 'packageName': 'com.example.a$i', 'firstInstallTime': 1, 'isSystemApp': false},
            ]
          : null,
    );
    // 写名单时会连方式一起写：打开时要的方式最后写
    CsSettingsStorage().setAppList(['com.example.a55'], SplitTunnelingMode.blacklist.value);
    CsSettingsStorage().setAppList(['com.example.a50'], SplitTunnelingMode.whitelist.value);
    await open(tester);
    expect(find.text('应用50').hitTestable(), findsOneWidget);

    await tester.drag(find.text('应用12'), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('应用50'), findsNothing);
    // 记下名字再按名字找：按序号找，每次取到的是当时排在那里的应用，换了一个也看不出来
    final name = tester.widget<Text>(find.textContaining(RegExp(r'^应用\d\d$')).hitTestable().at(2)).data!;
    final app = find.text(name);
    final before = tester.getTopLeft(app);
    await tester.tap(app);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(app), before);

    await pickMode(tester, '黑名单');
    expect(find.text('应用55').hitTestable(), findsOneWidget);
  });

  testWidgets('勾了又取消、只在搜索框里输入：都不算有修改，返回不问', (tester) async {
    CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.blacklist.value);
    await open(tester);
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '应用B');
    await tester.pumpAndSettle();
    expect(find.text('应用A'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃修改？'), findsNothing);
    expect(page, findsNothing);
  });

  testWidgets('没有修改：返回直接回去', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(CsIcons.arrowBack));
    await tester.pumpAndSettle();
    expect(find.text('放弃修改？'), findsNothing);
    expect(page, findsNothing);
  });

  testWidgets('改了没保存：返回先问；「继续编辑」留下，「放弃」回去且不保存；改回原样就不问', (tester) async {
    await open(tester);
    await pickMode(tester, '黑名单');
    await tester.tap(find.text('应用B'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CsIcons.arrowBack));
    await tester.pumpAndSettle();
    expect(find.text('放弃修改？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(page, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃修改？'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(CsSettingsStorage().getPerAppProxyMode(), SplitTunnelingMode.off.value);

    // 改了又改回原样：不算修改
    await tester.tap(find.byKey(const ValueKey('open-page')));
    await tester.pumpAndSettle();
    await pickMode(tester, '黑名单');
    await pickMode(tester, '关闭');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃修改？'), findsNothing);
    expect(page, findsNothing);
  });

  group('保存后的提示', () {
    Future<FakeFlutterSingBox> vpn(WidgetTester tester, ProxyState? state) async {
      final fake = FakeFlutterSingBox();
      final bloc = VpnBloc(singBox: fake);
      addTearDown(bloc.close);
      sl.registerSingleton<VpnBloc>(bloc);
      addTearDown(() => sl.unregister<VpnBloc>());
      if (state != null) {
        bloc.add(const VpnInitRequested());
        await tester.pump();
        fake.proxyStateController.add(state);
        await tester.pump();
        await tester.pump();
      }
      return fake;
    }

    Future<void> saveOnce(WidgetTester tester) async {
      await pickMode(tester, '黑名单');
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    testWidgets('未连接：只说「已保存」，没有「重新连接」', (tester) async {
      await vpn(tester, null);
      await open(tester);
      await saveOnce(tester);
      expect(find.text('已保存'), findsOneWidget);
      expect(find.text('重新连接'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('已连接：说「已保存，重新连接后生效」，带「重新连接」；点了就重连', (tester) async {
      await vpn(tester, const ProxyStarted());
      var reconnects = 0;
      await open(tester, onReconnect: () async => reconnects++);
      await saveOnce(tester);
      expect(find.text('已保存，重新连接后生效'), findsOneWidget);
      await tester.tap(find.text('重新连接'));
      await tester.pumpAndSettle();
      expect(reconnects, 1);
    });
  
    testWidgets('正在连接：说「已保存，重新连接后生效」，不给「重新连接」（这时点了不会重载）', (tester) async {
      await vpn(tester, const ProxyStarting());
      await open(tester);
      await saveOnce(tester);
      expect(find.text('已保存，重新连接后生效'), findsOneWidget);
      expect(find.text('重新连接'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('已连接：点「重新连接」出错了，用提示条报出来，不漏成未处理的异常', (tester) async {
      await vpn(tester, const ProxyStarted());
      await open(tester, onReconnect: () async => throw StateError('merge failed'));
      await saveOnce(tester);
      await tester.tap(find.text('重新连接'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('连接失败'), findsOneWidget);
      expect(find.textContaining('merge failed'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('应用列表读不到：写一句中文加「重试」，不写异常原文；重试读到了就列出来；转圈时读屏有名字', (tester) async {
    final semantics = tester.ensureSemantics();
    Completer<Object?>? reply;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'getLauncherApps') return null;
      if (reply == null) throw PlatformException(code: 'unavailable', message: 'boom');
      return reply.future;
    });
    CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.whitelist.value);
    await open(tester);
    expect(find.text('读不到应用列表'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
    expect(find.textContaining('PlatformException'), findsNothing);

    reply = Completer();
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(find.bySemanticsLabel('正在读取应用列表'), findsOneWidget);
    expect(find.text('读不到应用列表'), findsNothing);
    reply.complete([
      {'appName': '应用A', 'packageName': 'com.example.a', 'firstInstallTime': 1, 'isSystemApp': false},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('应用A'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('搜索框里的字离左边 18，和别的拼块一样', (tester) async {
    await open(tester);
    await pickMode(tester, '白名单');
    final box = find.byType(TextField);
    expect(tester.getRect(find.descendant(of: box, matching: find.byType(EditableText))).left - tester.getRect(box).left, 18);
  });

  testWidgets('应用列表下面还有时下沿渐隐，滚到底就不渐隐；搜索框的提示字是常规字重', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method != 'getLauncherApps'
          ? null
          : [
              for (var i = 0; i < 40; i++)
                {'appName': '应用$i', 'packageName': 'com.example.a$i', 'firstInstallTime': i, 'isSystemApp': false},
            ],
    );
    await open(tester);
    await pickMode(tester, '白名单');
    final fade = find.descendant(of: page, matching: find.byType(ShaderMask));
    expect(fade, findsOneWidget);
    expect(tester.widget<Text>(find.text('搜索应用')).style?.fontWeight, FontWeight.w400);
    final list = tester.state<ScrollableState>(
      find.descendant(of: find.descendant(of: page, matching: find.byType(CustomScrollView)), matching: find.byType(Scrollable)).first,
    );
    list.position.jumpTo(list.position.maxScrollExtent);
    await tester.pumpAndSettle();
    list.position.jumpTo(list.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(fade, findsNothing);
  });
}
