import 'dart:async';
import 'dart:io' show HandshakeException;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 检查更新的结果：拿到了最新版本号返回 true（启动时据此记下今天已经检查过），
/// 下载站和 GitHub 都读不到时返回 false（下次启动再试）。
void main() {
  late InterceptorsWrapper hook;
  tearDown(() => DioClient().dio.interceptors.remove(hook));

  Future<BuildContext> host(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
      ),
    );
    return tester.element(find.byKey(const ValueKey('home')));
  }

  testWidgets('拿到版本号（已是最新）：返回 true', (tester) async {
    hook = InterceptorsWrapper(
      onRequest: (o, h) => o.uri.toString() == siteVersionUrl
          // 测试里没有读 pubspec，当前版本是空串，按 0 比：v0 就是「已是最新」，不弹窗
          ? h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: '{"tag":"v0"}',
              ),
            )
          : h.reject(
              DioException(
                requestOptions: o,
                type: DioExceptionType.connectionError,
              ),
            ),
    );
    DioClient().dio.interceptors.add(hook);
    final context = await host(tester);

    // Dio 的拦截器链跑在真实的异步上，要在 runAsync 里等
    expect(
      await tester.runAsync(
        () => checkForUpdatesAndNotify(context, userTriggered: false),
      ),
      isTrue,
    );
  });

  testWidgets('发现新版本，但弹窗出来之前页面已经关掉：返回 false（没提醒到，不算检查过）', (tester) async {
    final reply = Completer<void>();
    hook = InterceptorsWrapper(
      onRequest: (o, h) async {
        await reply.future;
        h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v99.0.0"}'));
      },
    );
    DioClient().dio.interceptors.add(hook);
    final context = await host(tester);

    late Future<bool> result;
    // 请求在真实的异步里发出，停在 reply 上等着
    await tester.runAsync(() async {
      result = checkForUpdatesAndNotify(context, userTriggered: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    // 请求还没回来时页面换掉，原来的 context 不再挂载
    await tester.pumpWidget(const SizedBox());
    reply.complete();

    expect(await tester.runAsync(() => result), isFalse);
  });

  testWidgets('下载站和 GitHub 都读不到：返回 false', (tester) async {
    hook = InterceptorsWrapper(
      onRequest: (o, h) => h.reject(
        DioException(requestOptions: o, type: DioExceptionType.connectionError),
      ),
    );
    DioClient().dio.interceptors.add(hook);
    final context = await host(tester);

    expect(
      await tester.runAsync(
        () => checkForUpdatesAndNotify(context, userTriggered: false),
      ),
      isFalse,
    );
  });

  testWidgets('手动检查失败：只写看得懂的一句，不带异常原文', (tester) async {
    hook = InterceptorsWrapper(
      onRequest: (o, h) => h.reject(
        DioException(
          requestOptions: o,
          error: const HandshakeException('Handshake error in client'),
        ),
      ),
    );
    DioClient().dio.interceptors.add(hook);
    final context = await host(tester);

    expect(await tester.runAsync(() => checkForUpdatesAndNotify(context, userTriggered: true)), isFalse);
    await tester.pump();

    expect(find.text('检查更新失败，请稍后重试'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });
}
