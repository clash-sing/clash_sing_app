import 'dart:io' as io;

import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class UserAgentUtil {
  static final String appVersion = PubspecReader().version;
  static String? _cachedSingBoxVersion;

  static Future<String> getCoresInUserAgent() async {
    _cachedSingBoxVersion ??= await FlutterSingBox().getSingBoxVersion();
    return 'sing-box/$_cachedSingBoxVersion mihomo/1.19.21 v2ray/5.22.0';
  }

  static Future<String> getDefaultUserAgent() async {
    _cachedSingBoxVersion ??= await FlutterSingBox().getSingBoxVersion();
    final String cores = await getCoresInUserAgent();

    String deviceInfo = '';
    if (io.Platform.isIOS) {
      deviceInfo = '; iOS';
    } else if (io.Platform.isAndroid) {
      deviceInfo = '; Android';
    } else if (io.Platform.isWindows) {
      deviceInfo = '; Windows';
    } else if (io.Platform.isMacOS) {
      deviceInfo = '; Macintosh';
    } else if (io.Platform.isLinux) {
      deviceInfo = '; Linux';
    }
    // TODO: 临时去掉了 ClashSing/$appVersion
    return '(sing-box $_cachedSingBoxVersion$deviceInfo) $cores';
  }
}
