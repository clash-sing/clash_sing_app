import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// WebImportPageTv 注入化后的状态机测试（页面为顶层路由直接渲染，
/// 不经 ResponsiveLayout，与 isTvProvider 无关）：
/// 1. 服务启动后进入 waiting 态展示 URL；5 分钟无提交转 timeout 态；
/// 2. 手机重复提交幂等：仅首个有效提交触发一次导入，页面停在 success 态。
///
/// 真实 HTTP bind / POST 属真实 IO：FakeAsync 接管了计时器与微任务，
/// 页面状态机的续体排在 fake 队列、网络栈完成事件排在真实事件循环，
/// 两侧必须交替驱动（runAsync 等真实延时 + pump 刷 fake 队列）。
void main() {
  late WebImportService service;
  // 本用例文件各用例构建的内存库（tearDown 逐个关闭）
  final openedDbs = <AppDatabase>[];

  setUp(() {
    service = WebImportService.forTest();
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    // 读过的资源在 rootBundle 里留着一个 Future，它跟着读它的那条测试的假时钟：换了一条测试以后
    // 再等它，等不到。Windows、Linux 上合并配置要读插件的模板，每条测试前清掉
    rootBundle.clear();
  });

  tearDown(() async {
    await service.stop();
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 构建内存库并注册仓库（首启闭环 select→merge 全链路依赖，须真实事件循环）。
  Future<ProfileRepository> bootstrapDb(WidgetTester tester) async {
    late final ProfileRepository profiles;
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp(
        'web_import_page_tv_test',
      );
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      profiles = ProfileRepository(db: db);
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final ruleRepo = AppendRuleRepository(db: db);
      await ruleRepo.ready;
      sl.registerSingleton<AppendRuleRepository>(ruleRepo);
      openedDbs.add(db);
    });
    return profiles;
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Future<WebImportResult> Function(Uri link, String? name)? importProfile,
    int selectFailures = 0,
    int reloadFailures = 0,
    int initialProfileId = 0,
    GlobalKey<NavigatorState>? navigatorKey,
  }) {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = _FlakySelectCubit(
      vpnBloc: vpnBloc,
      failures: selectFailures,
      initialProfileId: initialProfileId,
    );
    addTearDown(profileCubit.close);
    final subsCubit = _FakeSubsCubit(failures: reloadFailures);
    addTearDown(subsCubit.close);
    // 页面内部经 get_it 取 SubsCubit（与生产接线一致）
    sl.registerSingleton<SubsCubit>(subsCubit);
    addTearDown(() => sl.unregister<SubsCubit>());
    // 页面内部经 get_it 取 ProfileCubit（与生产接线一致）
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());
    return tester.pumpWidget(
      MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: vpnBloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
          ],
          child: MaterialApp(
            // 给了 navigatorKey：首页是订阅列表，导入页由测试自己 push（走真实的路由进出）；
            // 同时接上全局提示条，页面离开后的提示条才看得到
            navigatorKey: navigatorKey,
            scaffoldMessengerKey: navigatorKey == null ? null : scaffoldMessengerKey,
            home: navigatorKey != null
                ? const Scaffold(body: Text('订阅列表'))
                : WebImportPageTv(
                    service: service,
                    importProfile: importProfile,
                  ),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
    );
  }

  /// 真实 IO 与 fake 帧循环交替驱动,直至 condition 为真
  Future<void> driveUntil(
    WidgetTester tester,
    bool Function() condition, {
    String what = '',
    int rounds = 200,
  }) async {
    for (var i = 0; i < rounds && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (!condition()) fail('等待超时: $what');
  }

  /// 用原始 Socket 向导入页的服务提交一个订阅链接（原因见「重复提交幂等」用例的注释）；
  /// 返回的 Completer 在收到响应后完成
  Future<Completer<void>> submit(WidgetTester tester, Uri base) async {
    final posted = Completer<void>();
    await tester.runAsync(() async {
      const body = 'url=https%3A%2F%2Fexample.com%2Fsub';
      final socket = await Socket.connect(base.host, base.port);
      socket.write(
        'POST /import HTTP/1.1\r\n'
        'Host: ${base.host}:${base.port}\r\n'
        'Content-Type: application/x-www-form-urlencoded\r\n'
        'Content-Length: ${utf8.encode(body).length}\r\n'
        'Connection: close\r\n'
        '\r\n'
        '$body',
      );
      unawaited(socket.cast<List<int>>().transform(utf8.decoder).join().then((_) => posted.complete()));
    });
    return posted;
  }

  /// 等待态才有的地址那一行
  final waitingPage = find.byKey(const ValueKey('tv-import-url'));

  Uri shownUrl(WidgetTester tester) =>
      Uri.parse(tester.widget<Text>(waitingPage).data!);

  /// 交替驱动一段时间，走完页面里的短延时（300ms 刷盘等）
  Future<void> settle(WidgetTester tester, {int rounds = 30}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('服务启动后 waiting 态展示地址,超时转 timeout 态', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester);

    // 真实 bind + 取局域网 IP 完成后进入 waiting 态
    final context = tester.element(find.byType(WebImportPageTv));
    await driveUntil(
      tester,
      () => tester.any(waitingPage),
      what: 'waiting 态',
    );
    // URL 以普通文字展示（http://IP:端口）
    final urlText = tester.widget<Text>(waitingPage).data;
    expect(urlText, isNotNull);
    expect(urlText, startsWith('http://'));

    // 二维码必须编码同一个地址：两者不一致会让手机扫出别的地址（静默失效），
    // 比不显示二维码更糟——这是加二维码这件事唯一的失效模式
    final qr = tester.widget<QrCodeView>(find.byType(QrCodeView));
    expect(qr.data, urlText);

    // 推进 5 分钟:页面兜底计时到点（service 内部 stop 无回调）→ timeout 态
    await tester.pump(const Duration(minutes: 5));
    expect(find.text(S.of(context).webImportTimeout), findsOneWidget);
    expect(service.isRunning, isFalse);

    // 超时后可以直接重试：回到等待态，服务重新监听
    await tester.tap(find.text(S.of(context).retry));
    await driveUntil(
      tester,
      () => tester.any(waitingPage),
      what: '重试后的 waiting 态',
    );
    expect(service.isRunning, isTrue);
  });

  testWidgets('重复提交幂等:仅首个触发导入并停在 success 态', (tester) async {
    // 首启闭环 select 会落 app_state 选中行（外键要求 profile 行真实存在），
    // 预置一行供导入结果指向
    final profiles = await bootstrapDb(tester);
    late ProfileEntry seeded;
    await tester.runAsync(() async {
      final id = await profiles.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: 'seed',
          url: 'https://example.com/seed',
        ),
        configJson: _minimalConfigJson,
      );
      seeded = profiles.getProfile(id)!;
    });
    var importCalls = 0;
    // gate 控制首个导入挂起,确保第二个 POST 到达时首个尚未完成
    final gate = Completer<WebImportResult>();
    await pumpPage(
      tester,
      importProfile: (link, name) async {
        importCalls++;
        return await gate.future;
      },
    );

    final context = tester.element(find.byType(WebImportPageTv));
    await driveUntil(
      tester,
      () => tester.any(waitingPage),
      what: 'waiting 态',
    );
    final urlText = tester.widget<Text>(waitingPage).data!;
    final base = Uri.parse(urlText);

    // 在真实 zone 内发起两个并发 POST（不等待完成,完成状态经 Completer 观测）;
    // 服务端处理依赖 fake 微任务推进,由 driveUntil 交替驱动。
    // 用原始 Socket 手写 HTTP 请求:flutter_test 会装全局 400 mock 的
    // HttpClient（该 SDK 下 HttpOverrides.global 仅有 setter 无法读回）,
    // Socket 不受其影响
    final codes = <int>[];
    final posted = Completer<void>();
    await tester.runAsync(() async {
      Future<void> post() async {
        const body = 'url=https%3A%2F%2Fexample.com%2Fsub';
        final socket = await Socket.connect(base.host, base.port);
        socket.write(
          'POST /import HTTP/1.1\r\n'
          'Host: ${base.host}:${base.port}\r\n'
          'Content-Type: application/x-www-form-urlencoded\r\n'
          'Content-Length: ${utf8.encode(body).length}\r\n'
          'Connection: close\r\n'
          '\r\n'
          '$body',
        );
        final raw = await socket.cast<List<int>>().transform(utf8.decoder).join();
        codes.add(int.parse(raw.split(' ')[1]));
        if (codes.length == 2) posted.complete();
      }
      post();
      post();
    });
    await driveUntil(tester, () => posted.isCompleted, what: '两次 POST 完成');

    // 两次均 200 但只触发一次导入（页面幂等防护丢弃第二个提交）
    expect(codes, unorderedEquals([200, 200]));
    expect(importCalls, 1);

    // 放行导入:页面停在 success 态（onSelectSubscription 等被 fake 掉）
    await tester.runAsync(() async {
      gate.complete((profile: seeded, skipped: 0));
    });
    await driveUntil(
      tester,
      () => tester.any(find.text(S.of(context).webImportSuccess)),
      what: 'success 态',
    );
    expect(importCalls, 1);
    // 导入时没跳过节点：成功页上不写「跳过 0 个」
    expect(find.text(S.of(context).skippedNodesRow(0)), findsNothing);

    // 交替驱动走完成功路径（stop/300ms 延迟/4s pop）,避免测试结束时
    // 残留 pending fake timer
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  });

  testWidgets('导入时跳过了节点：成功页上多一句「跳过 N 个配置有错或不支持的节点」；没跳过就不写', (tester) async {
    final profiles = await bootstrapDb(tester);
    late ProfileEntry seeded;
    await tester.runAsync(() async {
      final id = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'seed', url: 'https://example.com/seed'),
        configJson: _minimalConfigJson,
      );
      seeded = profiles.getProfile(id)!;
    });
    await pumpPage(tester, importProfile: (link, name) async => (profile: seeded, skipped: 2));

    final context = tester.element(find.byType(WebImportPageTv));
    final l10n = S.of(context);
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
    final base = Uri.parse(tester.widget<Text>(waitingPage).data!);
    final posted = Completer<void>();
    await tester.runAsync(() async {
      const body = 'url=https%3A%2F%2Fexample.com%2Fsub';
      final socket = await Socket.connect(base.host, base.port);
      socket.write(
        'POST /import HTTP/1.1\r\n'
        'Host: ${base.host}:${base.port}\r\n'
        'Content-Type: application/x-www-form-urlencoded\r\n'
        'Content-Length: ${utf8.encode(body).length}\r\n'
        'Connection: close\r\n'
        '\r\n'
        '$body',
      );
      unawaited(socket.cast<List<int>>().transform(utf8.decoder).join().then((_) => posted.complete()));
    });
    await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
    await driveUntil(tester, () => tester.any(find.text(l10n.skippedNodesRow(2))), what: '跳过的那一句');
    expect(find.text(l10n.webImportSuccess), findsOneWidget);

    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  });

  testWidgets('提交后先显示「正在导入」，导入完成以后才显示成功', (tester) async {
    final profiles = await bootstrapDb(tester);
    late ProfileEntry seeded;
    await tester.runAsync(() async {
      final id = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'seed', url: 'https://example.com/seed'),
        configJson: _minimalConfigJson,
      );
      seeded = profiles.getProfile(id)!;
    });
    final gate = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => gate.future);
    final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

    final posted = await submit(tester, shownUrl(tester));
    await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportImporting)), what: '正在导入');
    // 订阅还在下载：不能先说成功
    expect(find.text(l10n.webImportSuccess), findsNothing);

    await tester.runAsync(() async => gate.complete((profile: seeded, skipped: 0)));
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
    expect(find.text(l10n.webImportImporting), findsNothing);
    await settle(tester);
  });

  testWidgets('导入成功后服务多留一小段时间再关：手机那边的结果页先发完', (tester) async {
    final profiles = await bootstrapDb(tester);
    late ProfileEntry seeded;
    await tester.runAsync(() async {
      final id = await profiles.addProfile(
        entry: ProfileEntry(id: 0, userOrder: 0, name: 'seed', url: 'https://example.com/seed'),
        configJson: _minimalConfigJson,
      );
      seeded = profiles.getProfile(id)!;
    });
    // 导入瞬间完成：服务若在成功的同一刻就强制关停，手机还没收完的结果页会被截断
    await pumpPage(tester, importProfile: (link, name) async => (profile: seeded, skipped: 0));
    final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

    await submit(tester, shownUrl(tester));
    // driveUntil 每轮推进 20ms：看到成功态时，成功之后最多过了 20ms
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
    expect(service.isRunning, isTrue);

    // 成功后不到 300ms（最多 250ms）：服务还在
    await tester.pump(const Duration(milliseconds: 230));
    expect(service.isRunning, isTrue, reason: '成功后不到 300ms 服务就关了');

    // 越过 300ms：服务关掉
    await tester.pump(const Duration(milliseconds: 100));
    expect(service.isRunning, isFalse);

    await settle(tester);
    expect(service.isRunning, isFalse);
  });

  testWidgets('导入失败后服务同样多留一小段时间再关：手机那边的结果页先发完', (tester) async {
    await bootstrapDb(tester);
    var imported = false;
    // 导入瞬间失败：服务若在失败的同一刻就强制关停，手机还没收完的结果页会被截断
    await pumpPage(
      tester,
      importProfile: (link, name) async {
        imported = true;
        throw Exception('boom');
      },
    );
    final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

    await submit(tester, shownUrl(tester));
    // driveUntil 每轮推进 20ms：看到导入被调用时，失败之后最多过了 20ms
    await driveUntil(tester, () => imported, what: '导入被调用');
    expect(service.isRunning, isTrue);

    // 失败后不到 300ms（最多 250ms）：服务还在，页面还没写失败
    await tester.pump(const Duration(milliseconds: 230));
    expect(service.isRunning, isTrue, reason: '失败后不到 300ms 服务就关了');
    expect(find.text(l10n.webImportFailed), findsNothing);

    // 越过 300ms：服务关掉，随后进入失败态
    await tester.pump(const Duration(milliseconds: 100));
    expect(service.isRunning, isFalse);
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
  });

  testWidgets('导入失败：页面上写出原因并给「重试」，按重试回到等待态', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(
      tester,
      importProfile: (link, name) async => throw DioException(
        requestOptions: RequestOptions(path: '/sub'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

    final posted = await submit(tester, shownUrl(tester));
    await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
    // 原因写在页面上（电视上的提示条一闪就过，离得远看不清）
    expect(find.text(l10n.errSubscriptionTimeout), findsOneWidget);
    expect(service.isRunning, isFalse);

    await tester.tap(find.text(l10n.retry));
    await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
    expect(service.isRunning, isTrue);
  });

  group('导入失败的原因：本地写文件出错时写原文', () {
    // 网页导入只收 http/https 链接，不存在「本地订阅文件读不了」；导入或落库之后抛出的
    // 文件错误是本机写配置文件失败，写成「文件读不了」会把人引到错的方向
    Future<void> failWith(WidgetTester tester, Object error, String expectedLine) async {
      await bootstrapDb(tester);
      await pumpPage(tester, importProfile: (link, name) async => throw error);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      expect(find.text(l10n.syncFailureFileUnreadable), findsNothing, reason: '写配置文件失败被写成了文件读不了');
      expect(find.text(expectedLine), findsOneWidget);
      expect(find.text(l10n.retry), findsOneWidget);
    }

    testWidgets('写配置文件失败（FileSystemException）：失败页写原文第一行', (tester) async {
      const error = FileSystemException('Cannot write file', '/data/example/profile_1.json');
      await failWith(tester, error, error.toString().split('\n').first.trim());
    });

    testWidgets('文案含 File not exists 的错误：失败页写原文第一行', (tester) async {
      await failWith(tester, Exception('File not exists'), 'Exception: File not exists');
    });
  });

  group('导入失败的原因：下载订阅出错', () {
    /// 导入抛出 [error]，走到失败页
    Future<S> failWith(WidgetTester tester, Object error) async {
      await bootstrapDb(tester);
      await pumpPage(tester, importProfile: (link, name) async => throw error);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      return l10n;
    }

    // Dio 的原文是给开发者看的英文；返回 3xx 等归不了类的，写和订阅下载失败一样的提示
    for (final (name, error, expected) in <(String, DioException, String Function(S, Object))>[
      (
        '连接中途断开',
        DioException(
          requestOptions: RequestOptions(path: 'https://example.com/sub'),
          type: DioExceptionType.unknown,
          error: const HttpException('Connection closed before full header was received'),
        ),
        (l10n, _) => l10n.errSubscriptionNetworkUnreachable,
      ),
      (
        '服务器返回 3xx',
        DioException(
          requestOptions: RequestOptions(path: 'https://example.com/sub'),
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: RequestOptions(path: 'https://example.com/sub'), statusCode: 302),
        ),
        (_, error) => translateSubscriptionError(error),
      ),
    ]) {
      testWidgets('$name：失败页不写 Dio 的英文原文，写看得懂的一句', (tester) async {
        final l10n = await failWith(tester, error);
        expect(find.textContaining('DioException'), findsNothing);
        expect(find.text(expected(l10n, error)), findsOneWidget);
        expect(find.text(l10n.retry), findsOneWidget);
      });
    }

    testWidgets('导入失败时把原始错误写进日志：页面上只有归类后的原因', (tester) async {
      final events = <LogEvent>[];
      void listener(LogEvent event) => events.add(event);
      Logger.addLogListener(listener);
      addTearDown(() => Logger.removeLogListener(listener));
      final error = Exception('示例：导入出错');

      await failWith(tester, error);
      expect(
        events.where((e) => e.level == Level.warning && identical(e.error, error)),
        isNotEmpty,
        reason: '导入失败的原始错误没有写进日志',
      );
    });
  });

  group('遥控器确认键重试', () {
    // 电视没有触摸屏：结果态出现时「重试」要直接拿到焦点，按确认键就能重试。
    // 这里不点按、不手动给焦点，焦点没拿到时按键没有反应
    testWidgets('超时态：按确认键重试，回到等待态', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

      await tester.pump(const Duration(minutes: 5));
      expect(find.text(l10n.webImportTimeout), findsOneWidget);
      expect(service.isRunning, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
      expect(service.isRunning, isTrue);
    });

    testWidgets('失败态：按确认键重试，回到等待态', (tester) async {
      await bootstrapDb(tester);
      await pumpPage(
        tester,
        importProfile: (link, name) async => throw DioException(
          requestOptions: RequestOptions(path: '/sub'),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      expect(find.text(l10n.errSubscriptionTimeout), findsOneWidget);
      expect(service.isRunning, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
      expect(service.isRunning, isTrue);
    });
  });

  group('焦点此前停在别处：进入结果态后按确认键仍是重试，不触发原来那一项', () {
    // 「重试」的 autofocus 在焦点作用域里已有焦点时不生效。页头没有返回键，
    // 这里在导入页旁边放一颗会退出页面的按钮，先把焦点放到它上面
    const elsewhere = ValueKey('elsewhere');
    Future<NavigatorState> openPage(
      WidgetTester tester, {
      Future<WebImportResult> Function(Uri link, String? name)? importProfile,
    }) async {
      final navigator = GlobalKey<NavigatorState>();
      await pumpPage(tester, navigatorKey: navigator);
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (context) => Material(
          child: Column(
            children: [
              TextButton(
                key: elsewhere,
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('别处'),
              ),
              Expanded(child: WebImportPageTv(service: service, importProfile: importProfile)),
            ],
          ),
        ),
      )));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      return navigator.currentState!;
    }

    /// 把焦点放到「别处」那颗按钮上
    Future<void> focusElsewhere(WidgetTester tester) async {
      final node = Focus.of(tester.element(find.descendant(of: find.byKey(elsewhere), matching: find.text('别处'))));
      node.requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, node, reason: '焦点没有落到「别处」上');
    }

    /// 结果态出现后按确认键：导入页必须还在（确认键触发的是重试，不是「别处」）
    Future<void> pressSelectExpectRetry(WidgetTester tester) async {
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WebImportPageTv), findsOneWidget, reason: '确认键触发了「别处」，导入页被弹出');
    }

    testWidgets('超时态：按确认键重试，回到等待态', (tester) async {
      await bootstrapDb(tester);
      await openPage(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      await focusElsewhere(tester);

      await tester.pump(const Duration(minutes: 5));
      expect(find.text(l10n.webImportTimeout), findsOneWidget);

      await pressSelectExpectRetry(tester);
      await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
      expect(service.isRunning, isTrue);
    });

    testWidgets('首次提交导入失败：按确认键重试，回到等待态', (tester) async {
      await bootstrapDb(tester);
      await openPage(
        tester,
        importProfile: (link, name) async => throw DioException(
          requestOptions: RequestOptions(path: '/sub'),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      await focusElsewhere(tester);

      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');

      await pressSelectExpectRetry(tester);
      await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
      expect(service.isRunning, isTrue);
    });

    testWidgets('导入页上面盖着对话框时进入超时态：焦点留在对话框里，不抢到下面的「重试」', (tester) async {
      await bootstrapDb(tester);
      final navigator = await openPage(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

      unawaited(showDialog<void>(
        context: navigator.context,
        builder: (_) => AlertDialog(
          content: const Text('示例对话框'),
          actions: [TextButton(autofocus: true, onPressed: () {}, child: const Text('知道了'))],
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final dialogFocus = FocusManager.instance.primaryFocus;
      expect(dialogFocus, isNotNull);

      await tester.pump(const Duration(minutes: 5));
      await tester.pump();
      await tester.pump();
      expect(find.text(l10n.webImportTimeout), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, dialogFocus, reason: '焦点被抢到了对话框下面的导入页');
    });

    for (final dialog in [false, true]) {
      testWidgets(dialog ? '成功态时上面盖着对话框：焦点留在对话框里' : '成功态：焦点从别处交给「完成」', (tester) async {
        await bootstrapDb(tester);
        final gate = Completer<WebImportResult>();
        final navigator = await openPage(tester, importProfile: (link, name) => gate.future);
        final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
        await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
        final posted = await submit(tester, shownUrl(tester));
        await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
        if (dialog) {
          unawaited(showDialog<void>(
            context: navigator.context,
            builder: (_) => AlertDialog(
              actions: [TextButton(autofocus: true, onPressed: () {}, child: const Text('知道了'))],
            ),
          ));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        } else {
          await focusElsewhere(tester);
        }
        final before = FocusManager.instance.primaryFocus;

        await tester.runAsync(() async => gate.complete((profile: null, skipped: 0)));
        await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
        await tester.pump();
        final done = Focus.of(tester.element(find.text(l10n.tvImportDone)));
        expect(done.hasPrimaryFocus, !dialog);
        if (dialog) expect(FocusManager.instance.primaryFocus, before);
        await settle(tester);
      });
    }

    testWidgets('启动时取不到局域网地址：按确认键重试，不退出导入页', (tester) async {
      final entered = Completer<void>();
      final gate = Completer<List<LanInterface>>();
      var calls = 0;
      service = WebImportService.forTest(
        listInterfaces: () {
          calls++;
          if (calls > 1) return Future.value(<LanInterface>[]);
          if (!entered.isCompleted) entered.complete();
          return gate.future;
        },
      );
      await bootstrapDb(tester);
      await openPage(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => entered.isCompleted, what: '进入网卡查询');
      await focusElsewhere(tester);

      await tester.runAsync(() async => gate.complete(<LanInterface>[]));
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      expect(find.text(l10n.webImportNoLanAddress), findsOneWidget);

      await pressSelectExpectRetry(tester);
      await driveUntil(tester, () => calls == 2, what: '重试后再次查询网卡');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: '重试后的 failed 态');
    });
  });

  testWidgets('取不到局域网地址：写明原因并给「重试」', (tester) async {
    service = WebImportService.forTest(listInterfaces: () async => []);
    await bootstrapDb(tester);
    await pumpPage(tester);
    final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
    await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
    expect(find.text(l10n.webImportNoLanAddress), findsOneWidget);
    expect(find.text(l10n.retry), findsOneWidget);
  });

  testWidgets('导入还没结束就离开页面：之后导入失败，不会关掉新打开的导入服务', (tester) async {
    await bootstrapDb(tester);
    final gate = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => gate.future);
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
    final posted = await submit(tester, shownUrl(tester));
    await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');

    // 离开页面（dispose 关掉服务），再打开一次导入（服务是同一个单例）
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      expect(await service.start(onSubmit: (_, _) {}), isNotNull);
    });
    expect(service.isRunning, isTrue);

    // 旧页面的导入这时才失败
    await tester.runAsync(() async => gate.completeError(Exception('boom')));
    await settle(tester);
    expect(service.isRunning, isTrue);
  });

  group('导入还没结束就按返回：导入的结果用提示条告诉用户', () {
    // 退出动画放长：动画期间导入页仍在树里（mounted），只是路由已经不再活动
    const exitDuration = Duration(seconds: 10);

    /// 在订阅列表上打开导入页，等到等待态、提交、导入挂起，然后按返回；返回控制导入结果的 gate。
    Future<Completer<WebImportResult>> openSubmitAndPop(WidgetTester tester, {int selectFailures = 0}) async {
      await bootstrapDb(tester);
      final gate = Completer<WebImportResult>();
      final navigator = GlobalKey<NavigatorState>();
      await pumpPage(tester, navigatorKey: navigator, selectFailures: selectFailures);
      unawaited(navigator.currentState!.push(PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: exitDuration,
        pageBuilder: (_, _, _) => WebImportPageTv(service: service, importProfile: (link, name) => gate.future),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportImporting)), what: '正在导入');

      // 按返回：路由开始退出
      navigator.currentState!.pop();
      await tester.pump();
      return gate;
    }

    /// 走完退出动画，直到导入页从树里移除
    Future<void> finishExit(WidgetTester tester) async {
      await tester.pump(exitDuration);
      await tester.pump(const Duration(milliseconds: 100));
    }

    Finder snackBarText(String text) => find.descendant(of: find.byType(SnackBar), matching: find.text(text));

    testWidgets('退出动画还没结束时导入失败：弹出提示条写明原因，页面随后离开', (tester) async {
      final gate = await openSubmitAndPop(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      // 退出动画进行中：导入页还在树里
      expect(find.byType(WebImportPageTv), findsOneWidget);

      await tester.runAsync(() async => gate.completeError(Exception('boom')));
      // 走完 300ms 等待与关服务；总时长远小于退出动画
      await settle(tester, rounds: 10);
      expect(find.byType(WebImportPageTv), findsOneWidget, reason: '退出动画应当还没结束');
      // 原因写在正在退出的页面上，会随页面消失；必须用提示条
      expect(snackBarText(l10n.tvImportFailedBecause('Exception: boom')), findsWidgets);
      expect(service.isRunning, isFalse);

      await finishExit(tester);
      expect(find.byType(WebImportPageTv), findsNothing);
      expect(find.text('订阅列表'), findsOneWidget);
    });

    for (final exited in [false, true]) {
      testWidgets('${exited ? '页面已经销毁之后' : '退出动画还没结束时'}导入成功：弹出提示条「订阅已导入」', (tester) async {
        final gate = await openSubmitAndPop(tester);
        final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
        if (exited) await finishExit(tester);
        expect(find.byType(WebImportPageTv), exited ? findsNothing : findsOneWidget);

        await tester.runAsync(() async => gate.complete((profile: null, skipped: 0)));
        await settle(tester, rounds: 10);
        expect(snackBarText(l10n.tvImportImportedToast), findsWidgets);

        if (!exited) await finishExit(tester);
        expect(find.text('订阅列表'), findsOneWidget);
        expect(service.isRunning, isFalse);
      });
    }

    testWidgets('页面已经销毁之后导入失败：弹出提示条写明原因', (tester) async {
      final gate = await openSubmitAndPop(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await finishExit(tester);
      expect(find.byType(WebImportPageTv), findsNothing);

      await tester.runAsync(() async => gate.completeError(Exception('boom')));
      await settle(tester, rounds: 10);
      expect(snackBarText(l10n.tvImportFailedBecause('Exception: boom')), findsWidgets);
      expect(service.isRunning, isFalse);
    });

    testWidgets('证书校验没过：提示条写和页面上一样的一句，带着站点名', (tester) async {
      final gate = await openSubmitAndPop(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await finishExit(tester);

      final error = DioException(
        requestOptions: RequestOptions(path: 'https://example.com/sub'),
        type: DioExceptionType.badCertificate,
      );
      await tester.runAsync(() async => gate.completeError(error));
      await settle(tester, rounds: 10);
      final reason = l10n.tvImportCertificateFailed('example.com');
      expect(reason, contains('example.com'));
      expect(snackBarText(l10n.tvImportFailedBecause(reason)), findsWidgets);
    });

    testWidgets('服务器出错：提示条写归类后的原因，不叫人去查链接', (tester) async {
      final gate = await openSubmitAndPop(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await finishExit(tester);

      final options = RequestOptions(path: 'https://example.com/sub');
      final error = DioException(
        requestOptions: options,
        response: Response<void>(requestOptions: options, statusCode: 503),
        type: DioExceptionType.badResponse,
      );
      await tester.runAsync(() async => gate.completeError(error));
      await settle(tester, rounds: 10);
      expect(snackBarText(l10n.tvImportFailedBecause(l10n.syncFailureServerError)), findsWidgets);
    });

    testWidgets('订阅已经加好、设为当前失败：提示条写「订阅已导入」，不写导入失败', (tester) async {
      final gate = await openSubmitAndPop(tester, selectFailures: 1);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await finishExit(tester);

      const profile = ProfileEntry(id: 1, userOrder: 1, name: '示例订阅', url: 'https://example.com/sub');
      await tester.runAsync(() async => gate.complete((profile: profile, skipped: 0)));
      await settle(tester, rounds: 10);
      expect((sl<ProfileCubit>() as _FlakySelectCubit).calls, 1, reason: '没有走到设为当前');
      expect(snackBarText(l10n.tvImportImportedToast), findsWidgets);
    });

    testWidgets('能归类的失败：提示条写类别，不写异常原文', (tester) async {
      final gate = await openSubmitAndPop(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await finishExit(tester);

      await tester.runAsync(() async => gate.completeError(Exception('Invalid base64 string')));
      await settle(tester, rounds: 10);
      expect(snackBarText(l10n.tvImportFailedBecause(l10n.syncFailureNotSubscription)), findsWidgets);
    });
  });

  group('订阅已落库、之后的步骤失败', () {
    /// 导入实现：真的往库里加一行，记下被调用了几次
    Future<WebImportResult> Function(Uri, String?) landing(ProfileRepository profiles, List<int> calls) =>
        (link, name) async {
          calls.add(1);
          final id = await profiles.addProfile(
            entry: ProfileEntry(id: 0, userOrder: 0, name: '示例订阅', url: link.toString()),
            configJson: _minimalConfigJson,
          );
          return (profile: profiles.getProfile(id), skipped: 0);
        };

    /// 按重试，然后一直驱动到成功页或失败页；修复前重试会回到等待态，
    /// 这时像用户那样在手机上再提交一次
    Future<void> retryAndDrive(WidgetTester tester, S l10n) async {
      await tester.tap(find.text(l10n.retry));
      await tester.pump();
      await driveUntil(
        tester,
        () =>
            tester.any(waitingPage) ||
            [l10n.webImportSuccess, l10n.webImportFailed].any((t) => tester.any(find.text(t))),
        what: '重试之后的状态',
      );
      if (tester.any(waitingPage)) {
        final posted = await submit(tester, shownUrl(tester));
        await driveUntil(tester, () => posted.isCompleted, what: '再次提交');
        await driveUntil(
          tester,
          () => tester.any(find.text(l10n.webImportSuccess)) || tester.any(find.text(l10n.webImportFailed)),
          what: '再次提交之后的结果',
        );
      }
    }

    Future<S> submitUntilFailed(WidgetTester tester) async {
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      expect(find.text(l10n.retry), findsOneWidget);
      return l10n;
    }

    testWidgets('设为当前失败：按重试只补做设为当前，进入成功态，库里只有一条订阅', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 1);
      final l10n = await submitUntilFailed(tester);
      expect(find.text('Exception: merge failed'), findsOneWidget);
      expect(find.byType(QrCodeView), findsNothing, reason: '订阅已经加好，失败和订阅无关');

      await retryAndDrive(tester, l10n);
      expect(calls.length, 1, reason: '按重试又导入了一遍');
      expect(profiles.getProfiles().length, 1);
      expect(find.text(l10n.webImportSuccess), findsOneWidget);
      expect(profiles.selectedProfileId, profiles.getProfiles().single.id);
      // 库里的选中值在落库时就已写好（库里原来没有订阅时自动选中），只看它分不出重试有没有设为当前：
      // 再看设为当前确实被调用并成功（首次失败一次、重试成功一次），当前订阅换成了这一条
      final cubit = sl<ProfileCubit>() as _FlakySelectCubit;
      expect(cubit.calls, 2, reason: '重试没有补做设为当前');
      expect(cubit.state.profileId, profiles.getProfiles().single.id);
      expect(service.isRunning, isFalse);
      await settle(tester);
    });

    testWidgets('设为当前失败：按遥控器确认键重试，只补做设为当前，进入成功态', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 1);
      final l10n = await submitUntilFailed(tester);

      // 不点按、不手动给焦点：「重试」进入失败态时要自己拿到焦点
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
      expect(calls.length, 1, reason: '按重试又导入了一遍');
      expect(profiles.getProfiles().length, 1);
      expect(profiles.selectedProfileId, profiles.getProfiles().single.id);
      // 库里的选中值在落库时就已写好（库里原来没有订阅时自动选中），只看它分不出重试有没有设为当前：
      // 再看设为当前确实被调用并成功（首次失败一次、重试成功一次），当前订阅换成了这一条
      final cubit = sl<ProfileCubit>() as _FlakySelectCubit;
      expect(cubit.calls, 2, reason: '重试没有补做设为当前');
      expect(cubit.state.profileId, profiles.getProfiles().single.id);
      expect(service.isRunning, isFalse);
      await settle(tester);
    });

    testWidgets('重试连按两下：只补做一次设为当前', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 1);
      final cubit = sl<ProfileCubit>() as _FlakySelectCubit;
      final l10n = await submitUntilFailed(tester);
      expect(cubit.calls, 1);

      // 同一帧里按两下（遥控器连按），页面还没来得及重建
      await tester.tap(find.text(l10n.retry));
      await tester.tap(find.text(l10n.retry), warnIfMissed: false);
      await tester.pump();
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
      await settle(tester);
      expect(cubit.calls, 2, reason: '重试一次只该补做一次设为当前');
    });

    testWidgets('设为当前连续失败：重试仍停在失败页、仍可重试，导入不再调用', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 2);
      final l10n = await submitUntilFailed(tester);

      await retryAndDrive(tester, l10n);
      expect(find.text(l10n.webImportFailed), findsOneWidget);
      expect(find.text(l10n.retry), findsOneWidget);
      expect(service.isRunning, isFalse);

      await retryAndDrive(tester, l10n);
      expect(find.text(l10n.webImportSuccess), findsOneWidget);
      expect(calls.length, 1, reason: '按重试又导入了一遍');
      expect(profiles.getProfiles().length, 1);
      await settle(tester);
    });

    testWidgets('设为当前连续失败：按确认键连续两次重试，第二次失败后「重试」仍拿到焦点', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 2);
      final l10n = await submitUntilFailed(tester);

      // 第一次重试：只补做设为当前，又失败，「重试」重新出现
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text(l10n.webImportImporting), findsOneWidget);
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: '第二次 failed 态');

      // 第二次重试：「重试」要再次拿到焦点，按确认键补做成功
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
      expect(calls.length, 1, reason: '按重试又导入了一遍');
      expect(profiles.getProfiles().length, 1);
      await settle(tester);
    });

    testWidgets('导入前已有当前订阅：不调用设为当前，落库后直接进入成功态', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      // 设为当前一旦被调用就会失败：成功态说明没有调用它
      await pumpPage(tester, importProfile: landing(profiles, calls), selectFailures: 1, initialProfileId: 1);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
      final posted = await submit(tester, shownUrl(tester));
      await driveUntil(tester, () => posted.isCompleted, what: 'POST 完成');
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportSuccess)), what: 'success 态');
      expect(calls.length, 1);
      expect(profiles.getProfiles().length, 1);
      await settle(tester);
    });

    testWidgets('刷新订阅列表失败：按重试不再导入，进入成功态', (tester) async {
      final profiles = await bootstrapDb(tester);
      final calls = <int>[];
      await pumpPage(tester, importProfile: landing(profiles, calls), reloadFailures: 1);
      final l10n = await submitUntilFailed(tester);

      await retryAndDrive(tester, l10n);
      expect(calls.length, 1, reason: '按重试又导入了一遍');
      expect(profiles.getProfiles().length, 1);
      expect(find.text(l10n.webImportSuccess), findsOneWidget);
      expect(profiles.selectedProfileId, profiles.getProfiles().single.id);
      // 首次在刷新列表时就失败、还没走到设为当前；重试要补做一次，当前订阅换成了这一条
      final cubit = sl<ProfileCubit>() as _FlakySelectCubit;
      expect(cubit.calls, 1, reason: '重试没有补做设为当前');
      expect(cubit.state.profileId, profiles.getProfiles().single.id);
      // 刷新列表是首次失败的那一步，重试要补做：首次 1 次（抛错）+ 重试 1 次（成功）
      final subs = sl<SubsCubit>() as _FakeSubsCubit;
      expect(subs.calls, 2, reason: '重试没有补做刷新订阅列表');
      await settle(tester);
    });
  });

  group('启动结果', () {
    testWidgets('服务启动超过 5 分钟才返回：页面停在超时态，重试后新一轮正常', (tester) async {
      final entered = Completer<void>();
      final gate = Completer<List<LanInterface>>();
      service = WebImportService.forTest(
        listInterfaces: () {
          if (!entered.isCompleted) entered.complete();
          return gate.future;
        },
      );
      await bootstrapDb(tester);
      await pumpPage(tester);
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => entered.isCompleted, what: '进入网卡查询');

      await tester.pump(const Duration(minutes: 5));
      expect(find.text(l10n.webImportTimeout), findsOneWidget);

      // 网卡查询这时才返回
      await tester.runAsync(() async => gate.complete([
            (name: 'wlan0', addresses: [InternetAddress('192.168.1.23')]),
          ]));
      await settle(tester, rounds: 10);
      expect(find.text(l10n.webImportTimeout), findsOneWidget, reason: '超时态被迟到的启动结果改写');
      expect(find.text(l10n.webImportFailed), findsNothing);
      expect(service.isRunning, isFalse);

      await tester.tap(find.text(l10n.retry));
      await driveUntil(tester, () => tester.any(waitingPage), what: '重试后的 waiting 态');
      expect(service.isRunning, isTrue);
    });

    testWidgets('端口绑定连续失败：失败页不写「取不到局域网地址」，仍给重试', (tester) async {
      await bootstrapDb(tester);
      await IOOverrides.runZoned(
        () => pumpPage(tester),
        serverSocketBind: (address, port, {backlog = 0, v6Only = false, shared = false}) =>
            Future.error(const SocketException('bind failed')),
      );
      final l10n = S.of(tester.element(find.byType(WebImportPageTv)));
      await driveUntil(tester, () => tester.any(find.text(l10n.webImportFailed)), what: 'failed 态');
      expect(find.text(l10n.webImportNoLanAddress), findsNothing, reason: '绑定端口失败被写成取不到局域网地址');
      expect(find.text(l10n.retry), findsOneWidget);
    });
  });

  testWidgets('离开页面时，旧页面晚一步的清理不关掉新页面已经起好的服务', (tester) async {
    await bootstrapDb(tester);
    await pumpPage(tester);
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');

    // 新页面先起好服务（路由退出动画期间，旧页面还没 dispose）
    await tester.runAsync(() async {
      expect(await service.start(onSubmit: (_, _) {}), isNotNull);
    });
    // 旧页面这时才 dispose
    await tester.pumpWidget(const SizedBox());
    await settle(tester, rounds: 5);
    expect(service.isRunning, isTrue);
  });

  testWidgets('打开页面时申请本地网络权限（Android 17 起手机要连进来需要它）', (tester) async {
    var asked = 0;
    // 导入页用自己的检查入口：被拒时的说明讲的是手机连不进导入页，不是连接时的局域网设备
    final original = webImportLocalNetworkPermissionChecker;
    webImportLocalNetworkPermissionChecker = (context) async {
      asked++;
      return true;
    };
    addTearDown(() => webImportLocalNetworkPermissionChecker = original);
    await bootstrapDb(tester);
    await pumpPage(tester);
    await driveUntil(tester, () => tester.any(waitingPage), what: 'waiting 态');
    expect(asked, 1);
  });

  test('用手机添加的订阅带默认的自动更新周期（和手机添加页一样是 1440 分钟）', () {
    final entry = WebImportPageTv.entryFor(
      SubscriptionFetchResult(
        singBox: SingBox.fromJson(jsonDecode(_minimalConfigJson) as Map<String, dynamic>),
        name: '示例订阅',
        outboundsCount: 2,
        lastUpdated: 0,
        subscribeUrl: 'https://example.com/sub',
        webPageUrl: '',
        isLocalFile: false,
      ),
    );
    expect(entry.autoUpdateInterval, 1440);
    expect(entry.url, 'https://example.com/sub');
  });
}

/// 最小的 sing-box 配置：只用来构造导入结果
const _minimalConfigJson = '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct"]},'
    '{"type":"direct","tag":"direct"}],"route":{}}';

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖;profileId=0 → hasProfile=false
/// （触发首启闭环路径）;reload 置空避免真实仓库读取链
class _FakeSubsCubit extends SubsCubit {
  _FakeSubsCubit({this.failures = 0});

  /// 前几次 reload 抛错（模拟订阅已落库、刷新列表时失败）
  int failures;

  /// reload 被调用的次数（含抛错的那几次）
  int calls = 0;

  @override
  SubsState get state => const SubsState();

  @override
  void reload() {
    calls++;
    if (failures > 0) {
      failures--;
      throw Exception('reload failed');
    }
  }
}

/// 前几次「设为当前」抛错（模拟合并配置时写文件失败），之后走真实的 select
class _FlakySelectCubit extends ProfileCubit {
  _FlakySelectCubit({required super.vpnBloc, required this.failures, super.initialProfileId});

  int failures;

  /// select 被调用的次数（含失败的）
  int calls = 0;

  @override
  Future<void> select(int profileId) async {
    calls++;
    if (failures > 0) {
      failures--;
      throw Exception('merge failed');
    }
    await super.select(profileId);
  }
}
