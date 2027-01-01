import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/app_update_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Windows「发现新版本」：在 App 内下载，下载好启动安装程序；macOS、Linux 仍去下载页。
class _FakeUpdater extends AppUpdater {
  _FakeUpdater() : super(dio: Dio());

  late var done = Completer<File>();
  late void Function(int, int) progress;
  CancelToken? token;
  final installed = <String>[];

  @override
  Future<File> download(
    String tag, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) {
    if (done.isCompleted) done = Completer<File>();
    progress = onProgress;
    token = cancelToken;
    return done.future;
  }

  @override
  Future<bool> canInstall() async => true;

  /// 安装程序在等管理员确认；点「否」时完成
  late var declined = Completer<void>();

  @override
  Future<void> install(File package) {
    installed.add(package.path);
    return declined.future;
  }

  void failInstall() => declined.completeError(const FileSystemException('没有这个文件'));

  void decline() {
    final waiting = declined;
    declined = Completer<void>();
    waiting.complete();
  }
}

void main() {
  const mb = 1024 * 1024;
  // 测试里没有读 pubspec，当前版本是空串，按 0 比
  final site = InterceptorsWrapper(
    onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9"}')),
  );
  late _FakeUpdater updater;
  late S l10n;
  late AppUpdater originalUpdater;

  setUp(() {
    SettingsStorage.mockInit();
    originalUpdater = AppUpdater.instance;
    AppUpdater.instance = updater = _FakeUpdater();
    DioClient().dio.interceptors.add(site);
  });
  tearDown(() {
    AppUpdater.instance = originalUpdater;
    DioClient().dio.interceptors.remove(site);
  });

  Future<void> open(WidgetTester tester, {double scale = 1, String locale = 'zh', Size size = const Size(960, 640)}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        theme: lightTheme,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
      ),
    );
    final context = tester.element(find.byKey(const ValueKey('home')));
    l10n = S.of(context);
    // Dio 的拦截器链跑在真实的异步上
    await tester.runAsync(() async {
      unawaited(checkForUpdatesAndNotify(context, userTriggered: true));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
  }

  const windows = TargetPlatformVariant({TargetPlatform.windows});

  testWidgets('点「更新」在 App 内下载，写进度，下载好启动安装程序', (tester) async {
    await open(tester);
    expect(tester.widget<DesktopPanel>(find.byType(DesktopPanel)).maxWidth, 400);
    expect(find.text(l10n.goToDownload), findsNothing);
    // 点「更新」之前就知道 App 会关、连接会断
    expect(find.textContaining(l10n.updateInstallNoteWindows), findsOneWidget);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    expect(find.text(l10n.updateDownloading('9.9.9')), findsOneWidget);
    // 安装会关掉 App，下载时就先说
    expect(find.text(l10n.updateInstallNoteWindows), findsOneWidget);
    updater.progress(16 * mb, 64 * mb);
    await tester.pump();
    expect(find.text('16.0 MB / 64.0 MB'), findsOneWidget);
    updater.done.complete(File('new.exe'));
    // 转圈一直在动，不能等画面停下
    await tester.pump();
    await tester.pump();
    expect(updater.installed, ['new.exe']);
  }, variant: windows);

  testWidgets('打开了「退出时保持代理开启」：更新时连接不断，不写「连接会断开」', (tester) async {
    SettingsStorage().keepProxyOnExit = true;
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    expect(find.text(l10n.updateInstallNoteWindows), findsNothing);
    expect(find.text(l10n.updateInstallNoteKeepProxy), findsOneWidget);
    updater.done.completeError(const FormatException());
    await tester.pumpAndSettle();
  }, variant: windows);

  testWidgets('等管理员确认时：写着要确认，没有键，Esc 也关不掉（安装程序已经启动了）', (tester) async {
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    updater.done.complete(File('new.exe'));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.updateInstalling('9.9.9')), findsOneWidget);
    expect(find.text(l10n.adminPromptWaiting), findsOneWidget);
    // 下载很快时上一步一闪而过，所以这里也写 App 会关、连接会断
    expect(find.text(l10n.updateInstallNoteWindows), findsOneWidget);
    // 没有键可以落焦点，读屏要播报，不然不知道状态变了
    expect(
      tester.takeAnnouncements().single.message,
      allOf(contains(l10n.updateInstallNoteWindows), contains(l10n.adminPromptWaiting)),
    );
    // 不放转圈：没有显卡时它占满处理器，安装反而慢下来
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.byType(DesktopPanelButton), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AppUpdateDialog), findsOneWidget);
  }, variant: windows);

  testWidgets('管理员确认点了「否」：对话框留着，能再点「安装」', (tester) async {
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    updater.done.complete(File('new.exe'));
    await tester.pump();
    await tester.pump();
    updater.decline();
    await tester.pumpAndSettle();
    expect(find.text(l10n.updateReady('9.9.9')), findsOneWidget);
    expect(Focus.of(tester.element(find.text(l10n.updateInstall))).hasFocus, isTrue);
    await tester.tap(find.text(l10n.updateInstall));
    await tester.pump();
    await tester.pump();
    expect(updater.installed, ['new.exe', 'new.exe']);
  }, variant: windows);

  testWidgets('安装包下载好以后没了（被安全软件隔离）：能重试，重新下载', (tester) async {
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    updater.done.complete(File('new.exe'));
    await tester.pump();
    await tester.pump();
    updater.failInstall();
    await tester.pumpAndSettle();
    expect(find.text(l10n.updateFailedTitle), findsOneWidget);
    await tester.tap(find.text(l10n.retry));
    await tester.pump();
    expect(find.text(l10n.updateDownloading('9.9.9')), findsOneWidget);
    updater.done.completeError(const FormatException());
    await tester.pumpAndSettle();
  }, variant: windows);

  testWidgets('回车是主动作，Esc 关掉并停下载', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text(l10n.updateDownloading('9.9.9')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(updater.token!.isCancelled, isTrue);
  }, variant: windows);

  testWidgets('下载失败：重试、前往下载、取消都在', (tester) async {
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    updater.done.completeError(const FormatException('签名不对'));
    await tester.pumpAndSettle();
    for (final label in [l10n.retry, l10n.goToDownload, l10n.cancel]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text(l10n.updateFailedMessageWindows), findsOneWidget);
    expect(tester.takeAnnouncements().single.message, contains(l10n.updateFailedTitle));
  }, variant: windows);

  for (final (what, error, reason) in [
    ('断网', DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError), '下载中断了。'),
    ('下到一半收不到数据', DioException(requestOptions: RequestOptions(), type: DioExceptionType.receiveTimeout), '下载中断了。'),
    ('收到一半对方断开', const HttpException('Connection closed while receiving data'), '下载中断了。'),
    ('安装包和清单不一样', const PackageMismatchException('sha256 不一致'), '安装包校验不符。'),
    ('没有权限写文件', const PathAccessException('update', OSError('Access is denied', 5)), '没有权限打开安装包。'),
    ('没有权限启动安装程序', const ProcessException('new.exe', [], 'Access is denied', 5), '没有权限打开安装包。'),
  ]) {
    testWidgets('没有完成更新（$what）：先写原因，再写怎么办；播报也带原因', (tester) async {
      await open(tester);
      await tester.tap(find.text(l10n.updateNow));
      await tester.pump();
      updater.done.completeError(error);
      await tester.pumpAndSettle();
      expect(find.text('$reason\n${l10n.updateFailedMessageWindows}'), findsOneWidget);
      expect(tester.takeAnnouncements().single.message, contains(reason));
    }, variant: windows);
  }

  testWidgets('认不出原因的（例如下载站没有这一版）：只写怎么办，不猜', (tester) async {
    await open(tester);
    await tester.tap(find.text(l10n.updateNow));
    await tester.pump();
    updater.done.completeError(
      DioException.badResponse(statusCode: 404, requestOptions: RequestOptions(), response: Response(requestOptions: RequestOptions())),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.updateFailedMessageWindows), findsOneWidget);
  }, variant: windows);

  for (final locale in ['zh', 'en']) {
    testWidgets('$locale，2 倍字号、最小的窗口：每一步按钮都露着', (tester) async {
      await open(tester, scale: 2, locale: locale, size: minimumWindowSize);
      for (final label in [l10n.updateNow, l10n.cancel]) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text(l10n.updateNow));
      await tester.pump();
      expect(find.text(l10n.cancel).hitTestable(), findsOneWidget);
      updater.done.completeError(const FormatException());
      await tester.pumpAndSettle();
      for (final label in [l10n.retry, l10n.goToDownload, l10n.cancel]) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }, variant: windows);
  }

  testWidgets('macOS、Linux：仍是「前往下载」', (tester) async {
    await open(tester);
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(find.text(l10n.goToDownload), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.linux}));
}
