import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 下载站的清单：最新版本，和每个安装包的大小、sha256、下载地址。
const String updateManifestUrl = 'https://dl.clashsing.com/manifest.json';

/// 安装包文件名里的架构名；没有对应的安装包时为 null。
String? apkAbi(Abi abi) => switch (abi) {
  Abi.androidArm64 => 'arm64-v8a',
  Abi.androidArm => 'armeabi-v7a',
  Abi.androidX64 => 'x86_64',
  _ => null,
};

typedef _Package = ({String name, int size, String sha256, String url, String githubUrl});

/// 安卓 App 内更新：下载新版本的安装包，交给系统安装。
///
/// 安装包是不是本项目发布的由系统把关：签名和已装的 App 不一样时，系统拒绝安装
/// （只对包名相同的比对，所以交给系统之前先核对包名，见 MainActivity.kt）。
/// 这里核对 sha256 只是为了发现下载损坏。
class AppUpdater {
  AppUpdater({
    Dio? dio,
    this._manifestUrl = updateManifestUrl,
    this._abi,
    this._cacheDir = getTemporaryDirectory,
    this._retryDelay = const Duration(seconds: 3),
    String Function()? userAgent,
  }) : _dio = dio ?? DioClient().dio,
       _userAgent =
           userAgent ??
           (() => updateCheckUserAgent(version: PubspecReader().version, platform: currentUpdateCheckPlatform()));

  /// 测试里换成假的。
  static AppUpdater instance = AppUpdater(abi: apkAbi(Abi.current()));

  static const _channel = MethodChannel(appMethodChannel);

  final Dio _dio;
  final String _manifestUrl;
  final String? _abi;
  final Future<Directory> Function() _cacheDir;
  final Duration _retryDelay;
  final String Function() _userAgent;

  /// 安装包放在缓存目录的 update/ 下（和 res/xml/update_paths.xml 一致）。
  Future<Directory> _updateDir() async => Directory(p.join((await _cacheDir()).path, 'update'));

  /// 下载 [tag] 的安装包，核对过才返回。[onProgress] 的两个参数是已下载和总共的字节数。
  ///
  /// 先从下载站下，断开时接着下；连续两次没有下到新内容，改从 GitHub 下。已经下好的不再下载。
  /// 清单读不到、里面没有这一版或这个架构的包、两边都下不了时抛出异常；取消时抛出取消的 [DioException]。
  Future<File> download(
    String tag, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final package = await _fetchPackage(tag, cancelToken);
    final dir = await _updateDir();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, package.name));
    await for (final other in dir.list()) {
      if (other.path != file.path) await other.delete(recursive: true);
    }

    // 文件到过的最大长度，超过它才算下到新内容：文件会变短（对方从头发，或内容不对删掉了），
    // 和上一次的长度比，重下同一段旧内容也会算成新内容，一直不换地址也不失败
    var farthest = await _sizeOf(file);
    // 连续几次没有下到新内容。弱网下断了好几次、但中间还在往下走的，一直接着下
    var stalled = 0;
    while (true) {
      final url = stalled < 2 ? package.url : package.githubUrl;
      Object error;
      try {
        await _append(url, file, package.size, onProgress, cancelToken);
        if (await _sha256Of(file) == package.sha256) return file;
        await file.delete();
        error = FormatException('安装包的 sha256 和清单不一致: $url');
      } catch (e) {
        if (cancelToken?.isCancelled ?? false) rethrow;
        error = e;
      }
      AppLogger.w('下载新版本失败: $url', error: error);
      final size = await _sizeOf(file);
      if (size > farthest) {
        farthest = size;
        stalled = 0;
      } else {
        stalled++;
      }
      if (stalled == 3) throw error;
      // 刚断开时（例如从 Wi-Fi 切到移动数据）马上再连多半也连不上
      await Future<void>.delayed(_retryDelay);
    }
  }

  static Future<int> _sizeOf(File file) async => await file.exists() ? await file.length() : 0;

  /// 删掉下载的安装包（已经是最新版本时用不到了）。
  Future<void> clearDownloads() async {
    final dir = await _updateDir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// 系统是否允许这个 App 安装应用。
  Future<bool> canInstall() async => await _channel.invokeMethod<bool>('canInstallApk') ?? false;

  /// 打开系统的「安装未知应用」设置页；设备没有这一页时抛出异常。
  Future<void> openInstallSettings() => _channel.invokeMethod<void>('openInstallSettings');

  /// 打开系统的安装界面。
  Future<void> install(File apk) => _channel.invokeMethod<void>('installApk', {'path': apk.path});

  Future<_Package> _fetchPackage(String tag, CancelToken? cancelToken) async {
    final manifest = jsonDecode(await _readManifest(cancelToken));
    // 撤回的版本仍留在 versions 里，所以要看 latest
    if (manifest case {'latest': final String latest, 'versions': final List<dynamic> versions} when latest == tag) {
      // 不拿 universal 代替：它的 versionCode 比 arm64 包小，系统会当成降级，装不上
      final name = 'ClashSing-Android-$tag-$_abi.apk';
      for (final version in versions) {
        if (version case {'tag': final String t, 'files': final List<dynamic> files} when t == tag) {
          for (final file in files) {
            if (file
                case {
                  'name': final String n,
                  'size': final int size,
                  'sha256': final String sha256,
                  'url': final String url,
                  'github_url': final String githubUrl,
                }
                when n == name) {
              return (name: name, size: size, sha256: sha256, url: url, githubUrl: githubUrl);
            }
          }
        }
      }
    }
    throw FormatException('下载站没有 $tag 的安装包（$_abi）');
  }

  /// 清单的内容，连不上时最多读 3 次。
  Future<String> _readManifest(CancelToken? cancelToken) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final resp = await _dio.get<String>(
          _manifestUrl,
          cancelToken: cancelToken,
          options: Options(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
            headers: {'User-Agent': _userAgent()},
            responseType: ResponseType.plain,
          ),
        );
        return resp.data ?? '';
      } on DioException {
        if (attempt == 3 || (cancelToken?.isCancelled ?? false)) rethrow;
        await Future<void>.delayed(_retryDelay);
      }
    }
  }

  /// 把 [url] 的内容接在 [file] 已有的内容后面，直到 [size]。
  Future<void> _append(
    String url,
    File file,
    int size,
    void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  ) async {
    var received = await _sizeOf(file);
    if (received >= size) return;
    final resp = await _dio.get<ResponseBody>(
      url,
      cancelToken: cancelToken,
      options: Options(
        connectTimeout: const Duration(seconds: 10),
        // 多久没有收到数据算断开，不是总时长
        receiveTimeout: const Duration(seconds: 20),
        headers: {'User-Agent': _userAgent(), if (received > 0) 'Range': 'bytes=$received-'},
        responseType: ResponseType.stream,
      ),
    );
    // 不是 206：对方从头发，旧内容不要了
    final resumed = resp.statusCode == HttpStatus.partialContent;
    if (!resumed) received = 0;
    final out = await file.open(mode: resumed ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in resp.data!.stream) {
        await out.writeFrom(chunk);
        received += chunk.length;
        onProgress(received, size);
      }
    } finally {
      await out.close();
    }
  }

  /// 在另一个 isolate 里算：几十 MB 在主 isolate 上算会让界面卡住。
  static Future<String> _sha256Of(File file) {
    final path = file.path;
    return Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());
  }
}
