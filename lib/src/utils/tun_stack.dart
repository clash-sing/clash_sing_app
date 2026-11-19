import 'dart:io' as io;

import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// Android 17 的系统版本号（API level）。
const int _android17 = 37;

/// 这台设备该用哪个隧道协议栈。null 表示不指定，由内核按默认选（mixed：系统 TCP + gvisor UDP）。
///
/// Android 17 起有「本地网络保护」：目标版本 37 及以上的应用，没有 `ACCESS_LOCAL_NETWORK`
/// 权限时，自己的套接字不能和本机网卡所在网段通信（TCP 表现为握手超时，没有任何报错）。
/// 内核的 system / mixed 协议栈在隧道地址 172.19.0.1 上开一个 TCP 监听来转发所有 TCP 连接，
/// 对端 172.19.0.2 落在隧道网卡自己的网段里，正好被拦：连接显示成功、UDP（QUIC）通、
/// TCP 全部超时。gvisor 协议栈在用户态处理 TCP，不开系统套接字，不受影响，也不需要向用户
/// 申请权限。
///
/// 实测（2026-11-19，目标版本 37）：三星 S24+ / Android 17 和 Android 17 模拟器上默认协议栈
/// TCP 全部超时；改成 gvisor，或者授予 ACCESS_LOCAL_NETWORK，都恢复；Android 16 不受影响。
///
/// 只在 Android 17 及以上换：旧系统没有这项限制，保持内核的默认选择（sing-box 默认用
/// 系统 TCP 协议栈；gvisor 在用户态处理 TCP，开销是否更大这次没有量）。
/// Android 上取不到系统版本时按最保险的来（gvisor 各版本都能用）。
String? tunStackFor({required bool isAndroid, required int? sdkInt}) {
  if (!isAndroid) return null;
  if (sdkInt == null || sdkInt >= _android17) return 'gvisor';
  return null;
}

/// 把协议栈写进配置里的 tun 入站。[stack] 为 null 时不动。
///
/// 直接改序列化以后的配置：插件的 `TunInbound` 模型里没有 `stack` 字段（sing-box 本身支持），
/// 订阅里自带的 `stack` 在解析成模型时就丢了，所以走到这里的入站都没有这个键。入站已经有
/// `stack` 时不覆盖，是给以后模型补上这个字段时留的。
///
/// 已知的缺口：原生侧开机自启、覆盖安装后自启、系统的「始终开启的 VPN」不经过这里，读的是
/// 上一次写出的文件。从没有这段逻辑的版本升上来（或系统从 16 升到 17）后的第一次自启，
/// 用的还是没有 `stack` 的旧配置，要在应用里断开重连一次才换过来。
void applyTunStack(Map<String, dynamic> config, String? stack) {
  if (stack == null) return;
  final inbounds = config['inbounds'];
  if (inbounds is! List) return;
  for (final inbound in inbounds) {
    if (inbound is Map && inbound['type'] == 'tun' && inbound['stack'] == null) {
      inbound['stack'] = stack;
    }
  }
}

/// 读系统版本的那一次调用。一台设备上系统版本不会变：读成功就一直复用；还没读完时再来的
/// 调用共用同一次读取；读失败就清掉，下一次重新读。
/// （`DeviceInfoPlugin` 的缓存是跟着实例的，每次新建实例都会再问一次原生侧。）
Future<int>? _sdkIntRead;

/// 测试用：设了以后 [resolveTunStack] 直接返回它的结果（测试宿主不是 Android，走不到真实判断）。
@visibleForTesting
Future<String?> Function()? debugResolveTunStack;

/// 测试用：清掉记住的系统版本。
@visibleForTesting
void debugResetTunStackCache() => _sdkIntRead = null;

Future<int> _readSdkInt() async => (await DeviceInfoPlugin().androidInfo).version.sdkInt;

/// 这台设备该用的隧道协议栈（见 [tunStackFor]）。[isAndroid] 与 [readSdkInt] 只给测试传。
Future<String?> resolveTunStack({bool? isAndroid, Future<int> Function()? readSdkInt}) async {
  final override = debugResolveTunStack;
  if (override != null) return override();
  if (!(isAndroid ?? io.Platform.isAndroid)) return null;
  final read = _sdkIntRead ??= Future<int>.sync(readSdkInt ?? _readSdkInt);
  int? sdkInt;
  try {
    sdkInt = await read;
  } catch (error) {
    // 只清自己等的这一次，不动别的调用后来发起的读取
    if (identical(_sdkIntRead, read)) _sdkIntRead = null;
    AppLogger.w('读取 Android 系统版本失败，隧道协议栈按 gvisor 处理', tag: 'TunStack', error: error);
  }
  return tunStackFor(isAndroid: true, sdkInt: sdkInt);
}
