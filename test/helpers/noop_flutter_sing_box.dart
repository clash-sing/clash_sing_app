import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 不触碰平台通道的插件替身：4 条内核流返回空流。
///
/// 供只需要构造 VpnBloc（而不驱动其状态流）的 widget 测试复用。
class NoopFlutterSingBox extends FlutterSingBox {
  @override
  Stream<ProxyState> get proxyStateStream => const Stream.empty();

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();

  @override
  Stream<List<ClientLog>> get logStream => const Stream.empty();
}
