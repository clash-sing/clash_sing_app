import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 未连接时「按右下角的电源键连接」写在页面的底板上，在电源键的正上方：
/// 不在任何可以点的块里面。
void main() {
  setUp(SettingsStorage.mockInit);
  group('只在需要的时候出现', powerHintOnceTests);
  Future<GoRouter> pumpShell(WidgetTester tester, {required int profileId, bool still = false}) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: profileId);
    addTearDown(profileCubit.close);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: path,
                    // 页面的底色是透明的（底板由主框架画）
                    builder: (c, s) => const Scaffold(backgroundColor: Colors.transparent),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: const Size(411, 890), disableAnimations: still),
        child: MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: vpnBloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
          ],
          child: MaterialApp.router(
            theme: lightTheme,
            scaffoldMessengerKey: scaffoldMessengerKey,
            routerConfig: router,
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  final hint = find.byKey(const ValueKey('power-hint'));
  double opacity(WidgetTester tester) =>
      tester.widget<AnimatedOpacity>(find.descendant(of: find.byType(PowerHint), matching: find.byType(AnimatedOpacity))).opacity;

  test('什么时候显示：手机主框架的主页上、有订阅、未连接或连接失败', () {
    bool shown(ConnectionPhase phase, {bool sub = true, bool home = true}) =>
        powerHintShown(phase: phase, hasSubscription: sub, onHome: home, everConnected: false, nudged: false);
    expect(shown(ConnectionPhase.idle), isTrue);
    expect(shown(ConnectionPhase.failed), isTrue);
    expect(shown(ConnectionPhase.connecting), isFalse);
    expect(shown(ConnectionPhase.connected), isFalse);
    expect(shown(ConnectionPhase.disconnecting), isFalse);
    // 没有订阅时电源键是「添加订阅」，这句话不成立
    expect(shown(ConnectionPhase.idle, sub: false), isFalse);
    // 别的页面有自己的内容，底板上不写
    expect(shown(ConnectionPhase.idle, home: false), isFalse);
  });

  testWidgets('主页未连接：淡色的一句话写在底板上，箭头对准电源键，在悬浮栏上方；不能点', (tester) async {
    await pumpShell(tester, profileId: 1);
    final l10n = S.of(tester.element(find.byType(PowerButton)));
    final tone = AppTone.of(tester.element(find.byType(PowerButton)));
    expect(opacity(tester), 1);
    final text = find.descendant(of: hint, matching: find.text(l10n.tapPowerHint));
    expect(text, findsOneWidget);
    final style = tester.widget<Text>(text).style!;
    expect(style.fontSize, 12);
    expect(style.fontWeight, FontWeight.w600);
    expect(style.color, tone.mut);

    final arrow = find.descendant(of: hint, matching: find.byIcon(CsIcons.expandMore));
    final power = tester.getRect(find.byType(PowerButton));
    // 箭头的中心对准电源键的中心
    expect(tester.getCenter(arrow).dx, closeTo(power.center.dx, 0.5));
    expect(IconTheme.of(tester.element(arrow)).color ?? tester.widget<Icon>(arrow).color, isNotNull);
    expect(tester.widget<Icon>(arrow).color, tone.mut);
    // 整个提示在悬浮栏的留白之上再留 8
    expect(tester.getRect(hint).bottom, closeTo(890 - kBarClearance - 8, 0.5));
    // 文字的右边和页面内容的右边（14）对齐
    expect(tester.getRect(text).right, closeTo(411 - 14, 0.5));
    // 不在任何能点的东西里面，自己也不接点击
    expect(
      tester
          .widgetList<IgnorePointer>(find.ancestor(of: hint, matching: find.byType(IgnorePointer)))
          .any((w) => w.ignoring),
      isTrue,
    );
  });

  testWidgets('切到别的页面：淡出，读屏也读不到；切回主页再出现', (tester) async {
    final router = await pumpShell(tester, profileId: 1);
    final handle = tester.ensureSemantics();
    final l10n = S.of(tester.element(find.byType(PowerButton)));
    expect(find.semantics.byLabel(l10n.tapPowerHint), findsOneWidget);

    router.go('/subs');
    await tester.pump();
    expect(opacity(tester), 0);
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel(l10n.tapPowerHint), findsNothing);

    router.go('/');
    await tester.pumpAndSettle();
    expect(opacity(tester), 1);
    expect(find.semantics.byLabel(l10n.tapPowerHint), findsOneWidget);
    handle.dispose();
  });

  testWidgets('换页时底部栏自己重画，不带着底板那一层（底色、这句提示）一起重画', (tester) async {
    final router = await pumpShell(tester, profileId: 1);
    // 最近的重画边界
    RenderObject boundaryOf(Finder f) {
      RenderObject? o = tester.renderObject(f);
      while (o != null && !o.isRepaintBoundary) {
        o = o.parent;
      }
      return o!;
    }

    // 底板（没连接时的那层底色）所在的那一层
    final shell = boundaryOf(find.descendant(of: find.byType(WashBackground), matching: find.byType(ColoredBox)).first);
    // 换页的每一帧数一数：这一层的画面被重新录制了几次
    int stamp() {
      // 这一层自己录制的画面：它的图层下面直接挂着的那些 PictureLayer
      final layer = shell.debugLayer;
      if (layer is! ContainerLayer) return 0;
      var hash = 0;
      for (Layer? c = layer.firstChild; c != null; c = c.nextSibling) {
        if (c is PictureLayer) hash = Object.hash(hash, identityHashCode(c.picture));
      }
      return hash;
    }

    var last = stamp();
    var repaints = 0;
    router.go('/subs');
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = stamp();
      if (now != last) repaints++;
      last = now;
    }
    await tester.pumpAndSettle();
    // 提示淡出（200ms，约 12 帧）是这一层自己的事；除此之外不该每帧都重画
    // 没隔开时是 24 帧里重画二十来次；隔开以后是 0（提示的淡出在它自己的一层里）
    expect(repaints, lessThanOrEqualTo(2), reason: '底板那一层在 24 帧里重画了 $repaints 次');
    // 底部栏不在同一层里
    expect(boundaryOf(find.byType(PowerButton)), isNot(same(shell)));
  });

  testWidgets('没有订阅：不写这句话', (tester) async {
    await pumpShell(tester, profileId: 0);
    expect(opacity(tester), 0);
  });

  testWidgets('系统关了动画：直接出现和消失，不淡入淡出', (tester) async {
    final router = await pumpShell(tester, profileId: 1, still: true);
    Duration duration() => tester
        .widget<AnimatedOpacity>(find.descendant(of: find.byType(PowerHint), matching: find.byType(AnimatedOpacity)))
        .duration;
    expect(duration(), Duration.zero);
    router.go('/subs');
    await tester.pump();
    expect(opacity(tester), 0);
  });
}

/// 这句话是给第一次用的人看的引导，不是常驻的装饰：连上过一次以后就不再常驻；
/// 之后只在人点了「要连接才能用」的东西时出现几秒。
void powerHintOnceTests() {
  Widget host(ConnectionPhase phase, {VpnErrorKind? failure, String? detail, Locale? locale, double scale = 1, bool onHome = true}) => MaterialApp(
    theme: lightTheme,
    locale: locale ?? const Locale('zh'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: Stack(
        children: [
          Positioned(
            right: 0,
            bottom: 100,
            left: 0,
            child: PowerHintHost(
              phase: phase,
              failure: failure,
              failureDetail: detail,
              hasSubscription: true,
              onHome: onHome,
              textRight: 14,
              arrowCenterFromRight: 46,
            ),
          ),
        ],
      ),
    ),
  );
  double opacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.ancestor(of: find.byKey(const ValueKey('power-hint')), matching: find.byType(AnimatedOpacity)))
      .opacity;

  setUp(SettingsStorage.mockInit);

  group('连接失败：原因写在电源键上方，留到下一次开始连接', () {
    final reason = find.byKey(const ValueKey('power-hint-reason'));
    final retry = find.byKey(const ValueKey('power-hint-retry'));
    final line = find.byKey(const ValueKey('power-hint-text'));

    testWidgets('没给 VPN 权限：一句「没有 VPN 权限，再点一次，在系统提示里点「确定」」，报警红；连上过、没被提示也一直在', (tester) async {
      SettingsStorage.instance.everConnected = true;
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.permissionDenied));
      await tester.pumpAndSettle();
      final tone = AppTone.of(tester.element(line));
      expect(opacity(tester), 1);
      expect(tester.widget<Text>(line).data, '没有 VPN 权限，再点一次，在系统提示里点「确定」');
      expect(tester.widget<Text>(line).style!.color, tone.bad);
      expect(tester.widget<Icon>(find.byIcon(CsIcons.expandMore)).color, tone.bad);
      expect(find.text('按右下角的电源键连接'), findsNothing);
      // 不是只留几秒
      await tester.pump(const Duration(seconds: 30));
      expect(opacity(tester), 1);
      // 读屏逐项浏览读得到；不是 liveRegion（失败由阶段播报说一次；原因在手机上由 VpnErrorListener 播报，宽屏由提示条说）
      final node = tester.getSemantics(line);
      expect(node.label, '没有 VPN 权限，再点一次，在系统提示里点「确定」');
      expect(node.flagsCollection.isLiveRegion, isFalse);
      handle.dispose();
    });

    testWidgets('规则集下载失败 / 其它原因', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.ruleSetDownload));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '规则集下载失败，再点一次重试');
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.other));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '再点一次重试');
    });

    for (final (locale, detail, text) in [
      (const Locale('zh'), 'start service: listen tcp 127.0.0.1:2080: bind: address already in use', '本机的端口 2080 被别的程序占用了：关掉占用它的程序再连接。'),
      (const Locale('zh'), 'decode config: outbounds[3]: unknown field', '连接失败：订阅的配置有问题，先更新订阅，还不行就联系服务商'),
      (const Locale('en'), 'decode config: outbounds[3]: unknown field', lookupS(const Locale('en')).connectFailBadConfigTouch),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('说得明白的其它原因（$text，$scale 倍字号）：一直写着，写得全，不写「再点一次重试」', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(411, 890);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            host(ConnectionPhase.failed, failure: VpnErrorKind.other, detail: detail, locale: locale, scale: scale),
          );
          await tester.pumpAndSettle();
          expect(tester.widget<Text>(line).data, text);
          expect(tester.renderObject<RenderParagraph>(find.descendant(of: line, matching: find.byType(RichText))).didExceedMaxLines, isFalse);
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 30));
          expect(opacity(tester), 1);
        });
      }
    }

    testWidgets('认不出的原因：照旧只写「再点一次重试」', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.other, detail: 'something else'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '再点一次重试');
    });

    testWidgets('连不上系统服务：只写原因和怎么办', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.serviceNotRunning));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '连不上系统服务。请重试，有提示时按提示安装或启动。');
    });

    testWidgets('内核文件写不进去：只写原因和怎么办', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.kernelFiles));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '内核文件写不进去，现在不能连接。请检查磁盘空间和安全软件，然后重试。');
    });

    testWidgets('读不到当前订阅的配置文件：只写原因和怎么办，不写「再点一次重试」（重试没有用）', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.configMissing));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '读不到当前订阅的配置文件，请更新这个订阅或换一个订阅');
      expect(find.textContaining('再点一次重试'), findsNothing);
    });

    testWidgets('开始连接：撤掉；回到未连接（连上过）也不出现，引导句照旧是淡色', (tester) async {
      SettingsStorage.instance.everConnected = true;
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.permissionDenied));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(ConnectionPhase.connecting));
      await tester.pumpAndSettle();
      expect(opacity(tester), 0);
      await tester.pumpWidget(host(ConnectionPhase.idle));
      await tester.pumpAndSettle();
      expect(opacity(tester), 0);
      SettingsStorage.instance.everConnected = false;
      await tester.pumpWidget(host(ConnectionPhase.connecting));
      await tester.pumpWidget(host(ConnectionPhase.idle));
      await tester.pumpAndSettle();
      expect(opacity(tester), 1);
      final hintText = find.text('按右下角的电源键连接');
      expect(tester.widget<Text>(hintText).style!.color, AppTone.of(tester.element(hintText)).mut);
    });

    testWidgets('不在主页：不写（和引导句同一条规则）', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.permissionDenied, onHome: false));
      await tester.pumpAndSettle();
      expect(opacity(tester), 0);
    });

    bool cut(WidgetTester tester, Finder f) =>
        tester.renderObject<RenderParagraph>(find.descendant(of: f, matching: find.byType(RichText))).didExceedMaxLines;

    // 测试字体每个字是字号见方的方块：12 号时一个字 12 宽
    testWidgets('没给 VPN 权限、字号很大、连两行都放不下：整句折行写全，「怎么办」那半句不丢（手机上没有提示条兜底）', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.permissionDenied, scale: 2.0));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, '没有 VPN 权限，再点一次，在系统提示里点「确定」');
      expect(cut(tester, line), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('电源键上方那一行显示得出来时报给 VpnErrorListener（在主页、有订阅）；不在主页时不报', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.idle));
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isTrue);
      await tester.pumpWidget(host(ConnectionPhase.idle, onHome: false));
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isFalse);
    });

    testWidgets('主页上面压着整页或对话框时不报（那里看不到这一行，提示条照弹）；关掉以后再报', (tester) async {
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.other));
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isTrue);
      final NavigatorState navigator = tester.state(find.byType(Navigator));

      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isFalse, reason: '整页');
      navigator.pop();
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isTrue);

      unawaited(showDialog<void>(context: navigator.context, builder: (_) => const SizedBox()));
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isFalse, reason: '对话框');
      navigator.pop();
      await tester.pumpAndSettle();
      expect(powerHintCanShowFailure.value, isTrue);
    });

    testWidgets('一行放不下：两行、靠右，上面原因、下面「再点一次重试」，都不截断', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(240, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(ConnectionPhase.failed, failure: VpnErrorKind.ruleSetDownload, scale: 1.3));
      await tester.pumpAndSettle();
      expect(line, findsNothing);
      expect(tester.widget<Text>(reason).data, '规则集下载失败');
      expect(tester.widget<Text>(retry).data, '再点一次重试');
      expect(cut(tester, reason), isFalse);
      expect(cut(tester, retry), isFalse);
      expect(tester.getRect(reason).right, moreOrLessEquals(tester.getRect(retry).right, epsilon: 0.5));
      expect(tester.getRect(reason).right, moreOrLessEquals(240 - 14, epsilon: 0.5));
      expect(tester.getRect(reason).bottom, lessThanOrEqualTo(tester.getRect(retry).top + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('两行也放不下（规则集下载失败）：只留原因，最多两行，不溢出', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(200, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        host(ConnectionPhase.failed, failure: VpnErrorKind.ruleSetDownload, locale: const Locale('en'), scale: 2),
      );
      await tester.pumpAndSettle();
      expect(line, findsNothing);
      expect(retry, findsNothing);
      expect(tester.widget<Text>(reason).data, 'Rules not loaded');
      expect(tester.widget<Text>(reason).maxLines, 2);
      expect(tester.takeException(), isNull);
    });
  });

  test('显示条件：从没连上过才常驻；连上过以后只在被提示的那几秒里出现', () {
    bool shown({required bool ever, required bool nudged, ConnectionPhase phase = ConnectionPhase.idle}) =>
        powerHintShown(phase: phase, hasSubscription: true, onHome: true, everConnected: ever, nudged: nudged);
    expect(shown(ever: false, nudged: false), isTrue);
    expect(shown(ever: true, nudged: false), isFalse);
    expect(shown(ever: true, nudged: true), isTrue);
    expect(shown(ever: true, nudged: true, phase: ConnectionPhase.connected), isFalse);
    expect(shown(ever: false, nudged: false, phase: ConnectionPhase.connecting), isFalse);
  });

  testWidgets('第一次用：未连接时常驻；连上一次以后记下来，断开后不再常驻', (tester) async {
    await tester.pumpWidget(host(ConnectionPhase.idle));
    expect(opacity(tester), 1);
    expect(SettingsStorage.instance.everConnected, isFalse);

    await tester.pumpWidget(host(ConnectionPhase.connected));
    expect(SettingsStorage.instance.everConnected, isTrue);
    expect(opacity(tester), 0);

    await tester.pumpWidget(host(ConnectionPhase.idle));
    await tester.pumpAndSettle();
    expect(opacity(tester), 0);
  });

  testWidgets('连上过以后：点了要连接才能用的东西（电源键鼓一下的同时）出现三秒，然后自己消失', (tester) async {
    SettingsStorage.instance.everConnected = true;
    await tester.pumpWidget(host(ConnectionPhase.idle));
    expect(opacity(tester), 0);

    powerNudge.fire();
    await tester.pump();
    expect(opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 2900));
    expect(opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacity(tester), 0);
    await tester.pumpAndSettle();
  });

  testWidgets('被提示的那几秒里连上了：马上消失', (tester) async {
    SettingsStorage.instance.everConnected = true;
    await tester.pumpWidget(host(ConnectionPhase.idle));
    powerNudge.fire();
    await tester.pump();
    await tester.pumpWidget(host(ConnectionPhase.connecting));
    expect(opacity(tester), 0);
    await tester.pump(const Duration(seconds: 4));
  });
}
