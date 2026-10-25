import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  setUp(() {
    service = WebImportService.forTest();
    ProfileStorage.mockInit();
  });
  tearDown(() async {
    await service.stop();
  });

  ProviderContainer buildContainer() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Future<Profile?> Function(Uri link, String? name)? importProfile,
  }) {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    final subsCubit = _FakeSubsCubit();
    addTearDown(subsCubit.close);
    // 页面内部经 get_it 取 SubsCubit（与生产接线一致）
    sl.registerSingleton<SubsCubit>(subsCubit);
    addTearDown(() => sl.unregister<SubsCubit>());
    // 页面内部经 get_it 取 ProfileCubit（与生产接线一致）
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());
    return tester.pumpWidget(
      UncontrolledProviderScope(
        container: buildContainer(),
        child: MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: vpnBloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
          ],
          child: MaterialApp(
            home: WebImportPageTv(
              service: service,
              importProfile: importProfile,
            ),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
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

  testWidgets('服务启动后 waiting 态展示地址,超时转 timeout 态', (tester) async {
    await pumpPage(tester);

    // 真实 bind + 取局域网 IP 完成后进入 waiting 态
    final context = tester.element(find.byType(WebImportPageTv));
    await driveUntil(
      tester,
      () => tester.any(find.text(S.of(context).webImportWaiting)),
      what: 'waiting 态',
    );
    // URL 以 SelectableText 展示（http://IP:端口）
    final urlText = tester.widget<SelectableText>(find.byType(SelectableText)).data;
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
  });

  testWidgets('重复提交幂等:仅首个触发导入并停在 success 态', (tester) async {
    var importCalls = 0;
    // gate 控制首个导入挂起,确保第二个 POST 到达时首个尚未完成
    final gate = Completer<Profile?>();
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
      () => tester.any(find.text(S.of(context).webImportWaiting)),
      what: 'waiting 态',
    );
    final urlText = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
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
      gate.complete(_testProfile());
    });
    await driveUntil(
      tester,
      () => tester.any(find.text(S.of(context).webImportSuccess)),
      what: 'success 态',
    );
    expect(importCalls, 1);

    // 交替驱动走完成功路径（stop/300ms 延迟/4s pop）,避免测试结束时
    // 残留 pending fake timer
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  });
}

/// 构造测试用 Profile（构造参数以 flutter_sing_box 导出的模型为准）
Profile _testProfile() {
  return Profile(
    id: 1,
    order: 0,
    name: 'test',
    outboundsCount: null,
    typed: TypedProfile(
      type: ProfileType.remote,
      path: 'test.json',
      lastUpdated: 0,
    ),
  );
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖;profileId=0 → hasProfile=false
/// （触发首启闭环路径）;onSelectSubscription 置空避免 ProfileStorage 写入
/// 绕过真实 build / reload 中的 ProfileStorage（MMKV）读取
class _FakeSubsCubit extends SubsCubit {
  @override
  SubsState get state => const SubsState();

  @override
  void reload() {}
}
