import 'dart:io';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../utils/app_logger.dart';

/// Windows 端随包的根证书（Mozilla 的信任列表，来源见文件开头）。
///
/// Windows 自带的根证书很少，系统自己的网络组件碰到缺的会当场下载；Dart 只读系统里
/// 已经有的那些，不触发下载。新装的系统上，正常的 https 网站因此报 CERTIFICATE_VERIFY_FAILED：
/// 导入订阅、检查更新、查出口 IP 都失败。
///
/// 这里只补上缺的签发机构，系统里的照旧认；有效期、主机名、证书链照样全部校验。
/// macOS 和安卓用系统自己的一整份，不需要。
abstract final class BundledRootCerts {
  static const String asset = 'assets/certs/mozilla-roots.crt';

  /// 让 App 里之后新建的 [HttpClient] 都认随包的根证书；要在第一次联网之前调用。
  /// 装上了返回 true。不是 Windows 时什么都不做；读取失败只记日志，照旧用系统的。
  /// [isWindows]、[bundle] 供测试替换。
  static Future<bool> install({bool? isWindows, AssetBundle? bundle}) async {
    if (!(isWindows ?? Platform.isWindows)) return false;
    try {
      final data = await (bundle ?? rootBundle).load(asset);
      final context = SecurityContext(withTrustedRoots: true)
        ..setTrustedCertificatesBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      HttpOverrides.global = _BundledRootsOverrides(context);
      return true;
    } catch (error, stackTrace) {
      AppLogger.w('随包的根证书加载失败，只用系统里的', error: error, stackTrace: stackTrace, tag: 'RootCerts');
      return false;
    }
  }
}

class _BundledRootsOverrides extends HttpOverrides {
  _BundledRootsOverrides(this._context);

  final SecurityContext _context;

  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context ?? _context);
}
