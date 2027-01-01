import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/app_update_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';
import '../../helpers/tv_mode_helper.dart';

/// 安卓「发现新版本」：更新 → 下载 →（允许安装应用）→ 系统的安装界面；哪一步不成都能去下载页。
class _FakeUpdater extends AppUpdater {
  _FakeUpdater() : super(dio: Dio());

  /// 用到时才建：在 setUp 里建的话不归测试的假时钟管，完成了也收不到
  late var done = Completer<File>();
  int downloads = 0;
  late void Function(int, int) progress;
  CancelToken? token;
  bool allowed = true;
  bool hasSettingsPage = true;
  int settingsOpened = 0;
  final installed = <String>[];

  @override
  Future<File> download(
    String tag, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) {
    downloads++;
    if (done.isCompleted) done = Completer<File>();
    progress = onProgress;
    token = cancelToken;
    return done.future;
  }

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async {
    if (!hasSettingsPage) throw PlatformException(code: 'error');
    settingsOpened++;
  }

  @override
  Future<void> install(File apk) async => installed.add(apk.path);
}

void main() {
  const page = 'https://example.com/download';
  const mb = 1024 * 1024;
  final apk = File('/cache/update/new.apk');
  late _FakeUpdater updater;
  late RecordingVpnBloc vpn;
  late S l10n;
  late AppUpdater original;

  setUp(() {
    original = AppUpdater.instance;
    AppUpdater.instance = updater = _FakeUpdater();
    vpn = RecordingVpnBloc();
  });
  tearDown(() => AppUpdater.instance = original);

  Future<void> open(
    WidgetTester tester, {
    bool tv = false,
    double scale = 1,
    Locale locale = const Locale('zh'),
  }) async {
    await setTvMode(tv);
    addTearDown(resetTvMode);
    tester.view.physicalSize = tv ? const Size(960, 540) : const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: tv ? tvLightTheme : lightTheme,
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
        ),
      ),
    );
    final context = tester.element(find.byKey(const ValueKey('home')));
    l10n = S.of(context);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const AppUpdateDialog(tag: 'v9.9.9', message: 'v9.9.9 / 2.4.0', downloadUrl: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 进度条没有总数时一直在动，不能用 pumpAndSettle
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settle(tester);
  }

  Future<void> background(WidgetTester tester) async {
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
  }

  Future<void> foreground(WidgetTester tester) async {
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
  }

  Future<void> resume(WidgetTester tester) async {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
  }

  /// 拿着焦点的那颗按钮上的字（电视）
  String? focusedLabel(WidgetTester tester) {
    for (final item in find.byType(TvListItem).evaluate()) {
      final surface = find.descendant(of: find.byWidget(item.widget), matching: find.byType(TvSurface));
      if (Focus.of(tester.element(surface.first)).hasPrimaryFocus) {
        return ((item.widget as TvListItem).title as Text).data;
      }
    }
    return null;
  }

  testWidgets('点「更新」才开始下载；写已下载和总共的大小；下载好直接打开安装界面', (tester) async {
    await open(tester);
    expect(find.text('v9.9.9 / 2.4.0'), findsOneWidget);
    expect(updater.token, isNull, reason: '没点「更新」不能下载');

    await press(tester, l10n.updateNow);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNull);
    expect(find.text(l10n.updateInstallNote), findsOneWidget, reason: '安装前就要说会断开');

    updater.progress(10 * mb, 40 * mb);
    await tester.pump();
    expect(find.text('10.0 MB / 40.0 MB'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.25);

    updater.done.complete(apk);
    await settle(tester);
    expect(updater.installed, [apk.path]);

    // 在系统的安装界面点了取消，回来还能再装
    await press(tester, l10n.updateInstall);
    expect(updater.installed, [apk.path, apk.path]);
  });

  testWidgets('手机：标题和底部面板一样是 16 号；「更新」是实底的深蓝胶囊，「取消」没有底，都不小于 48', (tester) async {
    await open(tester);
    final tone = AppTone.of(tester.element(find.byType(AlertDialog)));
    final title = tester.renderObject<RenderParagraph>(find.text(l10n.updateAvailableTitle)).text.style!;
    expect((title.fontSize, title.fontWeight), (16, FontWeight.w700));
    Capsule? capsule(String label) =>
        tester.widgetList<Capsule>(find.ancestor(of: find.text(label), matching: find.byType(Capsule))).firstOrNull;
    expect(capsule(l10n.updateNow)?.color, tone.sel);
    expect(tester.renderObject<RenderParagraph>(find.text(l10n.updateNow)).text.style!.color, tone.onSel);
    expect(capsule(l10n.cancel), isNull);
    expect(tester.getSize(find.widgetWithText(Pressable, l10n.updateNow)).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.widgetWithText(TextButton, l10n.cancel)).height, greaterThanOrEqualTo(48));

    // 下载中只有「取消」：它不是要人去点的动作，不画实底
    await press(tester, l10n.updateNow);
    expect(find.byType(Capsule), findsNothing);
  });

  testWidgets('手机，2 倍字号、英文：没有下载成功的三颗键都放得下', (tester) async {
    await open(tester, scale: 2, locale: const Locale('en'));
    await press(tester, l10n.updateNow);
    updater.done.completeError(const SocketException(''));
    await settle(tester);
    expect(tester.takeException(), isNull);
    for (final label in [l10n.retry, l10n.goToDownload, l10n.cancel]) {
      final at = tester.getRect(find.text(label));
      expect(at.left >= 0 && at.right <= 360, isTrue, reason: '$label $at');
    }
  });

  /// 下载好，走到打开安装界面这一步
  Future<void> downloaded(WidgetTester tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    updater.done.complete(apk);
    await settle(tester);
  }

  testWidgets('连着的时候：先断开，等断开了才打开安装界面', (tester) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    expect(vpn.events, [isA<VpnStopRequested>()]);
    expect(updater.installed, isEmpty, reason: '隧道还在时被覆盖安装，系统会一直拦住这个 App 的网络');

    vpn.push(const VpnState(proxyState: ProxyStopping()));
    await settle(tester);
    expect(updater.installed, isEmpty);

    vpn.push(const VpnState());
    await settle(tester);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('没有连着：不发断开，直接打开安装界面', (tester) async {
    await downloaded(tester);
    expect(vpn.events, isEmpty);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('系统还不允许安装应用：先不断开', (tester) async {
    updater.allowed = false;
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    expect(find.text(l10n.updateAllowInstallTitle), findsOneWidget);
    expect(vpn.events, isEmpty);
  });

  testWidgets('断开迟迟没有完成：5 秒后照样能装', (tester) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('等断开时点了「取消」：不再打开安装界面，断开以后重新连上', (tester) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    await press(tester, l10n.cancel);
    expect(vpn.events, [isA<VpnStopRequested>()], reason: '还没断开时发连接，内核不理');
    vpn.push(const VpnState());
    await settle(tester);
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(updater.installed, isEmpty);
    expect(vpn.events.last, isA<VpnStartRequested>());
  });

  testWidgets('等断开时又点「安装」：只打开一次安装界面', (tester) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    await press(tester, l10n.updateInstall);
    vpn.push(const VpnState());
    await settle(tester);
    expect(vpn.events, [isA<VpnStopRequested>()]);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('等断开时 App 到了后台：停在「安装」，回来再点', (tester) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await downloaded(tester);
    await background(tester);
    vpn.push(const VpnState());
    await settle(tester);
    expect(updater.installed, isEmpty, reason: 'App 在后台时系统不让打开安装界面');
    await foreground(tester);
    await press(tester, l10n.updateInstall);
    expect(updater.installed, [apk.path]);
  });

  for (final back in [false, true]) {
    testWidgets('断开以后没有装，${back ? '按返回键' : '点「取消」'}关掉对话框：重新连上', (tester) async {
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      await downloaded(tester);
      vpn.push(const VpnState());
      await settle(tester);
      expect(vpn.events, [isA<VpnStopRequested>()]);
      if (back) {
        await tester.binding.handlePopRoute();
        await settle(tester);
      } else {
        await press(tester, l10n.cancel);
      }
      expect(find.byType(AppUpdateDialog), findsNothing);
      expect(vpn.events, [isA<VpnStopRequested>(), isA<VpnStartRequested>()]);
    });
  }

  testWidgets('本来就没有连着：关掉对话框不去连接', (tester) async {
    await downloaded(tester);
    await press(tester, l10n.cancel);
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(vpn.events, isEmpty);
  });

  testWidgets('下载中点「取消」：对话框关掉，下载停下', (tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    await press(tester, l10n.cancel);
    expect(find.byType(AlertDialog), findsNothing);
    expect(updater.token!.isCancelled, isTrue);
    updater.done.completeError(DioException(requestOptions: RequestOptions(), type: DioExceptionType.cancel));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  for (final tv in [false, true]) {
    testWidgets('${tv ? '电视' : '手机'}连按两下「更新」：第二下不会停掉下载', (tester) async {
      await open(tester, tv: tv);
      Future<void> hit(String label) =>
          tv ? tester.sendKeyEvent(LogicalKeyboardKey.select) : tester.tap(find.text(label));
      await hit(l10n.updateNow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await hit(l10n.cancel);
      await settle(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(updater.token!.isCancelled, isFalse);

      // 看清以后再按，照常取消
      await hit(l10n.cancel);
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(updater.token!.isCancelled, isTrue);
    });
  }

  testWidgets('手机上没有下载成功：能原地重试；下载好了却打不开设置页的，不给「重试」', (tester) async {
    updater
      ..allowed = false
      ..hasSettingsPage = false;
    await open(tester);
    await press(tester, l10n.updateNow);
    updater.done.completeError(const SocketException(''));
    await settle(tester);
    expect(find.text(l10n.goToDownload), findsOneWidget);
    await press(tester, l10n.retry);
    expect(updater.downloads, 2);

    updater.done.complete(apk);
    await settle(tester);
    await press(tester, l10n.goToSettings);
    expect(find.text(l10n.goToDownload), findsOneWidget);
    expect(find.text(l10n.retry), findsNothing);
  });

  testWidgets('下载中碰到对话框外面：不关，不停', (tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(updater.token!.isCancelled, isFalse);
  });

  testWidgets('系统还不允许安装应用：先说明，去设置打开以后回来接着装', (tester) async {
    updater.allowed = false;
    await open(tester);
    await press(tester, l10n.updateNow);
    updater.done.complete(apk);
    await settle(tester);
    expect(find.text(l10n.updateAllowInstallMessage), findsOneWidget);
    expect(updater.settingsOpened, 0, reason: '先说明，用户点了才去设置');

    await press(tester, l10n.goToSettings);
    expect(updater.settingsOpened, 1);
    await resume(tester);
    expect(updater.installed, isEmpty, reason: '没打开开关就回来');
    expect(find.text(l10n.updateAllowInstallMessage), findsOneWidget);

    updater.allowed = true;
    await resume(tester);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('下载好时 App 在后台：不打开安装界面，回来点「安装」', (tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    await background(tester);
    updater.done.complete(apk);
    await tester.pump();
    expect(updater.installed, isEmpty);
    await foreground(tester);
    expect(updater.installed, isEmpty);
    await press(tester, l10n.updateInstall);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('App 在后台时系统断了它的网络：不算失败，回到前台接着下', (tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    await background(tester);
    updater.done.completeError(const SocketException(''));
    await tester.pump();
    expect(updater.downloads, 1, reason: '还在后台，再试也连不上');

    await foreground(tester);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(updater.downloads, 2);
    updater.done.complete(apk);
    await settle(tester);
    expect(updater.installed, [apk.path]);
  });

  testWidgets('在后台断开、回到前台才报出来：也接着下；在前台再失败才算失败', (tester) async {
    await open(tester);
    await press(tester, l10n.updateNow);
    await background(tester);
    await foreground(tester);
    updater.done.completeError(const SocketException(''));
    await settle(tester);
    expect(updater.downloads, 2);
    expect(find.text(l10n.updateFailedTitle), findsNothing);

    updater.done.completeError(const SocketException(''));
    await settle(tester);
    expect(updater.downloads, 2);
    expect(find.text(l10n.updateFailedTitle), findsOneWidget);
  });

  testWidgets('手机上没有下载成功：「前往下载」打开下载页', (tester) async {
    final opened = <String>[];
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
    await open(tester);
    await press(tester, l10n.updateNow);
    updater.done.completeError(const FormatException());
    await settle(tester);
    expect(find.text(l10n.updateFailedMessage), findsOneWidget);
    await press(tester, l10n.goToDownload);
    expect(opened, [page]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('电视：每一步焦点都在主动作上；打不开设置页时给下载页的二维码', (tester) async {
    updater
      ..allowed = false
      ..hasSettingsPage = false;
    await open(tester, tv: true);
    expect(focusedLabel(tester), l10n.updateNow);
    expect(find.byType(QrCodeView), findsNothing);

    Future<void> select() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await settle(tester);
    }

    await select();
    expect(focusedLabel(tester), l10n.cancel);
    updater.done.complete(apk);
    await settle(tester);
    expect(focusedLabel(tester), l10n.goToSettings);

    await select();
    expect(tester.widget<QrCodeView>(find.byType(QrCodeView)).data, page);
    expect(find.text(l10n.goToDownload), findsNothing, reason: '很多电视盒子没有浏览器');
    expect(focusedLabel(tester), l10n.tvUpdateGotIt);
    await select();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('电视下载失败：给二维码，也能原地重试；重试成功照常打开安装界面', (tester) async {
    await open(tester, tv: true);

    Future<void> select() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await settle(tester);
    }

    await select();
    updater.progress(10 * mb, 40 * mb);
    updater.done.completeError(const FormatException());
    await settle(tester);
    expect(find.text(l10n.updateFailedTitle), findsOneWidget);
    expect(tester.widget<QrCodeView>(find.byType(QrCodeView)).data, page);
    expect(find.text(l10n.tvUpdateGotIt), findsOneWidget);
    expect(focusedLabel(tester), l10n.retry, reason: '下载失败后焦点要在「重试」上');

    updater.done = Completer<File>();
    await select();
    expect(updater.downloads, 2);
    expect(find.text(l10n.updateDownloading('v9.9.9')), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
    expect(find.text('10.0 MB / 40.0 MB'), findsNothing, reason: '不显示上一次的进度');
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNull);
    expect(focusedLabel(tester), l10n.cancel);

    updater.done.complete(apk);
    await settle(tester);
    expect(updater.installed, [apk.path]);
  });

  // 字号放大到系统最大的 2 倍：哪一步都不溢出，按钮都在屏幕里
  for (final tv in [false, true]) {
    for (final locale in S.supportedLocales) {
      testWidgets('2 倍字号，$locale，${tv ? '电视' : '手机'}：每一步按钮都露着', (tester) async {
        updater.allowed = false;
        await open(tester, tv: tv, scale: 2, locale: locale);
        final screen = Offset.zero & tester.view.physicalSize;

        void check(List<String> labels) {
          expect(tester.takeException(), isNull);
          for (final label in labels) {
            final rect = tester.getRect(find.text(label));
            expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight), isTrue, reason: '$label $rect');
          }
        }

        check([l10n.updateNow, l10n.cancel]);
        await press(tester, l10n.updateNow);
        updater.progress(10 * mb, 40 * mb);
        await tester.pump();
        check([l10n.cancel]);
        updater.done.complete(apk);
        await settle(tester);
        check([l10n.goToSettings, l10n.cancel]);
        updater.hasSettingsPage = false;
        await press(tester, l10n.goToSettings);
        check([tv ? l10n.tvUpdateGotIt : l10n.goToDownload]);
      });
    }
  }

  for (final locale in S.supportedLocales) {
    testWidgets('2 倍字号，$locale，手机下载失败：三颗按钮都露着', (tester) async {
      await open(tester, scale: 2, locale: locale);
      await press(tester, l10n.updateNow);
      updater.done.completeError(const FormatException());
      await settle(tester);
      expect(tester.takeException(), isNull);
      final screen = Offset.zero & tester.view.physicalSize;
      for (final label in [l10n.retry, l10n.goToDownload, l10n.cancel]) {
        final rect = tester.getRect(find.text(label));
        expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight), isTrue, reason: '$label $rect');
      }
    });

    testWidgets('2 倍字号，$locale，电视下载失败：二维码和两颗按钮都露着', (tester) async {
      await open(tester, tv: true, scale: 2, locale: locale);
      await press(tester, l10n.updateNow);
      updater.done.completeError(const FormatException());
      await settle(tester);
      expect(tester.takeException(), isNull);
      final screen = Offset.zero & tester.view.physicalSize;
      for (final finder in [find.byType(QrCodeView), find.text(l10n.retry), find.text(l10n.tvUpdateGotIt)]) {
        expect(finder, findsOneWidget, reason: '下载失败这一步要有二维码、「重试」和「知道了」');
        final rect = tester.getRect(finder);
        expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight), isTrue, reason: '$finder $rect');
      }
      expect(tester.getSize(find.byType(QrCodeView)), const Size.square(160), reason: '二维码不能被按钮挤小');
    });
  }
}
