import 'dart:async';

import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
// fake_async 随 flutter_test 一起来（SDK 依赖），不单独声明
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io' as io;

void main() {
  test('HomeConnectCubit 成功加载 IP 信息', () async {
    final cubit = HomeConnectCubit(
      loader: () async => IpModel(ip: '1.2.3.4', version: IpVersion.ipv4),
    );
    addTearDown(cubit.close);

    await pumpEventQueue();

    expect(cubit.state.ipInfo?.ip, '1.2.3.4');
    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.error, isNull);
  });

  test('HomeConnectCubit 加载失败进入错误态', () async {
    final cubit = HomeConnectCubit(
      loader: () async => throw StateError('network down'),
    );
    addTearDown(cubit.close);

    await pumpEventQueue();

    expect(cubit.state.error, contains('network down'));
    expect(cubit.state.isLoading, isFalse);
  });

  test('WindowsServiceCubit 非 Windows 平台为 unsupported', () async {
    final cubit = WindowsServiceCubit(
      singBox: FlutterSingBox(),
    );
    addTearDown(cubit.close);

    await pumpEventQueue();

    // 测试运行在 host 平台；非 Windows 时直接 unsupported
    if (!io.Platform.isWindows) {
      expect(cubit.state.status, WindowsServiceStatus.unsupported);
    }
  });

  test('loader 一直不返回时超时进入错误态，不会永远停在加载中', () async {
    final never = Completer<IpModel?>();
    final cubit = HomeConnectCubit(
      loader: () => never.future,
      timeout: const Duration(milliseconds: 20),
    );
    addTearDown(cubit.close);

    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.error, contains('TimeoutException'));
  });

  test('重试后旧请求的迟到结果不会覆盖新状态', () async {
    final first = Completer<IpModel?>();
    final second = Completer<IpModel?>();
    var calls = 0;
    final cubit = HomeConnectCubit(
      loader: () {
        calls++;
        return calls == 1 ? first.future : second.future;
      },
      timeout: const Duration(seconds: 5),
    );
    addTearDown(cubit.close);
    await pumpEventQueue();

    final retry = cubit.refresh();
    await pumpEventQueue();
    second.complete(IpModel(ip: '2.2.2.2', version: IpVersion.ipv4));
    await retry;
    expect(cubit.state.ipInfo?.ip, '2.2.2.2');

    // 首次请求此刻才迟到返回，不能把已经刷新的结果覆盖回旧值
    first.complete(IpModel(ip: '1.1.1.1', version: IpVersion.ipv4));
    await pumpEventQueue();
    expect(cubit.state.ipInfo?.ip, '2.2.2.2');
    expect(cubit.state.isLoading, isFalse);
  });

  // 用假时钟（fake_async）：不等真实时间，慢的机器上也不会偶发失败
  group('取不到出口 IP 时自己再试几次（断网时连接、网络恢复后不用手动点刷新）', () {
    const d = [Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 45)];

    test('失败后悄悄重试：重试期间界面保持「未取到」，不闪加载；成功了换成地址', () {
      fakeAsync((async) {
        var calls = 0;
        final states = <HomeConnectState>[];
        final cubit = HomeConnectCubit(
          retryDelays: d,
          loader: () async {
            calls++;
            if (calls < 3) throw Exception('offline');
            return IpModel(ip: '9.9.9.9', version: IpVersion.ipv4);
          },
        );
        cubit.stream.listen(states.add);
        async.flushMicrotasks();
        expect(calls, 1);
        async.elapse(const Duration(seconds: 5));
        expect(calls, 2);
        async.elapse(const Duration(seconds: 15));
        expect(calls, 3);
        expect(cubit.state.ipInfo?.ip, '9.9.9.9');
        expect(cubit.state.error, isNull);
        // 第一次失败以后到成功之前，没有再出现过「加载中」
        final afterFirstFailure = states.skipWhile((s) => s.error == null).toList();
        expect(afterFirstFailure.where((s) => s.isLoading), isEmpty);
        cubit.close();
        async.flushMicrotasks();
      });
    });

    test('只试有限的几次：一直失败就停下，留着「未取到」', () {
      fakeAsync((async) {
        var calls = 0;
        final cubit = HomeConnectCubit(
          retryDelays: d,
          loader: () async {
            calls++;
            throw Exception('offline');
          },
        );
        async.flushMicrotasks();
        for (final wait in d) {
          async.elapse(wait);
        }
        // 再过很久也不再试
        async.elapse(const Duration(minutes: 10));
        expect(calls, 1 + d.length);
        expect(cubit.state.error, isNotNull);
        expect(cubit.state.isLoading, isFalse);
        cubit.close();
        async.flushMicrotasks();
      });
    });

    test('人点了刷新：之前排着的重试作废，按这一次重新算', () {
      fakeAsync((async) {
        var calls = 0;
        final cubit = HomeConnectCubit(
          retryDelays: const [Duration(seconds: 5)],
          loader: () async {
            calls++;
            if (calls == 2) return IpModel(ip: '8.8.8.8', version: IpVersion.ipv4);
            throw Exception('offline');
          },
        );
        async.flushMicrotasks();
        expect(calls, 1);
        cubit.refresh();
        async.flushMicrotasks();
        expect(cubit.state.ipInfo?.ip, '8.8.8.8');
        async.elapse(const Duration(seconds: 30));
        expect(calls, 2, reason: '成功以后不再重试，之前排的那一次也没有跑');
        cubit.close();
        async.flushMicrotasks();
      });
    });

    test('关掉以后不再重试', () {
      fakeAsync((async) {
        var calls = 0;
        final cubit = HomeConnectCubit(
          retryDelays: const [Duration(seconds: 5)],
          loader: () async {
            calls++;
            throw Exception('offline');
          },
        );
        async.flushMicrotasks();
        cubit.close();
        async.elapse(const Duration(seconds: 30));
        expect(calls, 1);
      });
    });
  });

  group('refresh(settle:)：等一会儿再取', () {
    test('马上写加载中，等够了才取；等待中又调用一次，重新等，只取一次', () {
      fakeAsync((async) {
        var calls = 0;
        final cubit = HomeConnectCubit(
          loader: () async {
            calls++;
            return IpModel(ip: '192.0.2.1', version: IpVersion.ipv4);
          },
        );
        async.flushMicrotasks();
        expect(calls, 1, reason: '前提：创建时取一次');
        cubit.refresh(settle: const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(cubit.state.isLoading, isTrue);
        async.elapse(const Duration(milliseconds: 900));
        cubit.refresh(settle: const Duration(seconds: 1));
        async.elapse(const Duration(milliseconds: 900));
        expect(calls, 1, reason: '还没等够就取了');
        async.elapse(const Duration(milliseconds: 100));
        expect(calls, 2);
        expect(cubit.state.isLoading, isFalse);
        cubit.close();
      });
    });

    test('等待中点了刷新：马上取，等着的那一次作废；关了以后不再取', () {
      fakeAsync((async) {
        var calls = 0;
        final cubit = HomeConnectCubit(
          loader: () async {
            calls++;
            return IpModel(ip: '192.0.2.1', version: IpVersion.ipv4);
          },
        );
        async.flushMicrotasks();
        cubit.refresh(settle: const Duration(seconds: 1));
        cubit.refresh();
        async.flushMicrotasks();
        expect(calls, 2);
        async.elapse(const Duration(seconds: 2));
        expect(calls, 2);
        cubit.refresh(settle: const Duration(seconds: 1));
        cubit.close();
        async.elapse(const Duration(seconds: 2));
        expect(calls, 2);
      });
    });
  });
}
