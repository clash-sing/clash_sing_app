import 'dart:io' as io;

import 'package:flutter/services.dart' show AssetBundle, FontLoader, rootBundle;

import '../utils/app_logger.dart';

/// Windows 端随包的中文字体（CsSansSC：Noto Sans SC 的 GB2312 子集，常规和粗体两档）。
///
/// 为了改善 Windows 上汉字的观感，只换汉字的字形，不增加字重：常规和粗体两档对应
/// 界面里最常用的两档，排在回退表里微软雅黑 UI 前面（见 DesktopLook.fontFallback），
/// 子集里没有的字仍由微软雅黑画。
/// 文件只进 Windows 包（pubspec 里 assets/fonts/ 是只给 Windows 的目录），
/// 所以不能在 fonts 段静态注册，要在 runApp 之前运行时注册。
abstract final class CjkFontLoader {
  /// FontLoader 注册名，与 DesktopLook.fontFallback 中的名字保持一致。
  static const String fontFamily = 'CsSansSC';

  /// 两档字重的文件；字重由文件里 OS/2 的 usWeightClass（400、700）决定。
  static const List<String> assets = ['assets/fonts/CsSansSC-400.ttf', 'assets/fonts/CsSansSC-700.ttf'];

  /// 注册成功返回 true。不是 Windows 时什么都不做；读取或注册失败只记日志。
  /// 有一个文件读不到时两档都不注册，汉字整体落回微软雅黑。
  /// [isWindows]、[bundle] 供测试替换。
  static Future<bool> load({bool? isWindows, AssetBundle? bundle}) async {
    if (!(isWindows ?? io.Platform.isWindows)) return false;
    final source = bundle ?? rootBundle;
    try {
      // 先把两个文件都读完再交给 FontLoader：直接把两个读取交给它时，两个都失败的话
      // 第二个的异常没有人接，会变成未捕获的异常
      final files = await Future.wait([for (final asset in assets) source.load(asset)]);
      final loader = FontLoader(fontFamily);
      for (final data in files) {
        loader.addFont(Future.value(data));
      }
      await loader.load();
      return true;
    } catch (error, stackTrace) {
      AppLogger.w(
        '中文字体加载失败，汉字将退回系统字体渲染',
        error: error,
        stackTrace: stackTrace,
        tag: 'CjkFont',
      );
      return false;
    }
  }
}
