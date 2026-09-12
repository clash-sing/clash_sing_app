import 'dart:io' as io;

import 'package:flutter/services.dart' show FontLoader, rootBundle;

import '../utils/app_logger.dart';

/// Windows 端彩色 emoji 字体加载器。
abstract final class EmojiFontLoader {
  /// FontLoader 注册名，与 app_theme.dart 中 fallback 列表保持一致。
  static const String fontFamily = 'NotoColorEmoji';

  static Future<bool> load() async {
    if (!io.Platform.isWindows) return false;
    try {
      final loader = FontLoader(fontFamily)
        ..addFont(rootBundle.load('assets/fonts/NotoColorEmoji.ttf'));
      await loader.load();
      return true;
    } catch (error, stackTrace) {
      AppLogger.w(
        'emoji 字体加载失败，emoji 将退回系统字体渲染',
        error: error,
        stackTrace: stackTrace,
        tag: 'EmojiFont',
      );
      return false;
    }
  }
}
