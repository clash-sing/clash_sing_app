import 'dart:async';

import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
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
}
