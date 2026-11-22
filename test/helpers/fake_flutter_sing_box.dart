import 'dart:async';

import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 只记录调用、不触碰平台通道的插件替身。
///
/// 4 条内核流用广播 controller 模拟；命令只记录调用字符串，便于断言顺序。
class FakeFlutterSingBox extends FlutterSingBox {
  final proxyStateController = StreamController<ProxyState>.broadcast();
  final clashModeController = StreamController<ClientClashMode>.broadcast();
  final groupController = StreamController<List<ClientGroup>>.broadcast();
  final clientStatusController = StreamController<ClientStatus>.broadcast();

  final List<String> calls = [];

  bool throwOnStart = false;
  bool throwOnStop = false;
  bool throwOnConnectedStatus = false;
  bool throwOnUrlTest = false;

  /// 非空时 startVpn 抛它（优先于 throwOnStart）。
  Object? startError;

  /// 非空时 startVpn 等它（用来把启动停在半路）。
  Completer<void>? startGate;

  @override
  Stream<ProxyState> get proxyStateStream => proxyStateController.stream;

  @override
  Stream<ClientClashMode> get clashModeStream => clashModeController.stream;

  @override
  Stream<List<ClientGroup>> get groupStream => groupController.stream;

  @override
  Stream<ClientStatus> get connectedStatusStream {
    if (throwOnConnectedStatus) {
      // 模拟 Windows 平台未实现该流
      throw UnimplementedError('connectedStatusStream');
    }
    return clientStatusController.stream;
  }

  @override
  Future<void> startVpn() async {
    calls.add('startVpn');
    if (startGate != null) await startGate!.future;
    if (startError != null) throw startError!;
    if (throwOnStart) throw StateError('startVpn failed');
  }

  @override
  Future<void> stopVpn() async {
    calls.add('stopVpn');
    if (throwOnStop) throw StateError('stopVpn failed');
  }

  @override
  Future<void> setClashMode(String clashMode) async =>
      calls.add('setClashMode:$clashMode');

  @override
  Future<void> selectOutbound({
    required String groupTag,
    required String outboundTag,
  }) async => calls.add('selectOutbound:$groupTag:$outboundTag');

  @override
  Future<void> setGroupExpand({
    required String groupTag,
    required bool isExpand,
  }) async => calls.add('setGroupExpand:$groupTag:$isExpand');

  @override
  Future<void> urlTest({required String groupTag}) async {
    calls.add('urlTest:$groupTag');
    if (throwOnUrlTest) throw StateError('urlTest failed');
  }

  @override
  Future<void> serviceReload() async => calls.add('serviceReload');

  /// 释放流控制器；每个用例结束调用，避免 pending event / 泄漏。
  Future<void> dispose() async {
    await proxyStateController.close();
    await clashModeController.close();
    await groupController.close();
    await clientStatusController.close();
  }
}
