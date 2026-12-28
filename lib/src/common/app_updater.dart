import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/common/release_signature.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/windows_installer.dart';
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

/// 下载的内容和签过名的清单不一样：可能是下载损坏，也可能不是本项目发布的。
class PackageMismatchException extends FormatException {
  const PackageMismatchException(super.message);
}

typedef _Package = ({String name, int size, String sha256, String url, String githubUrl});

/// 安卓和 Windows 的 App 内更新：下载新版本的安装包，再安装。
///
/// 安卓上安装包是不是本项目发布的由系统把关：签名和已装的 App 不一样时，系统拒绝安装
/// （只对包名相同的比对，所以交给系统之前先核对包名，见 MainActivity.kt）。
/// 核对 sha256 只是为了发现下载损坏。
///
/// Windows 的安装包没有代码签名，系统不把关：下载前先核对这一版 SHA256SUMS 的签名
/// （见 release_signature.dart），安装包的 sha256 要和里面写的一样。
class AppUpdater {
  AppUpdater({
    Dio? dio,
    this._manifestUrl = updateManifestUrl,
    this._abi,
    this._cacheDir = getTemporaryDirectory,
    this._retryDelay = const Duration(seconds: 3),
    String Function()? userAgent,
    this._verifySums,
    this._windowsInstaller,
  }) : _dio = dio ?? DioClient().dio,
       _userAgent =
           userAgent ??
           (() => updateCheckUserAgent(version: PubspecReader().version, platform: currentUpdateCheckPlatform()));

  /// 测试里换成假的。
  static AppUpdater instance = Platform.isWindows
      // 系统的临时目录是所有程序共用的，下载时会清空 update/，所以用 App 自己的缓存目录
      ? AppUpdater(cacheDir: getApplicationCacheDirectory, verifySums: verifyReleaseSums)
      : AppUpdater(abi: apkAbi(Abi.current()));

  static const _channel = MethodChannel(appMethodChannel);

  final Dio _dio;
  final String _manifestUrl;
  final String? _abi;
  final Future<Directory> Function() _cacheDir;
  final Duration _retryDelay;
  final String Function() _userAgent;

  /// 核对 SHA256SUMS 的签名；只有 Windows 有
  final bool Function(List<int> content, List<int> signature)? _verifySums;

  WindowsInstaller? _windowsInstaller;

  /// 最近一次下载的安装包核对过的 sha256
  String? _verifiedSha256;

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
    if (_verifySums != null) await _checkSource(package, cancelToken);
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
    // 哪一次的内容对不上就记着那一次：后来又断了网，说「下载中断」就没说到真正的原因
    PackageMismatchException? mismatch;
    while (true) {
      final url = stalled < 2 ? package.url : package.githubUrl;
      Object error;
      try {
        await _append(url, file, package.size, onProgress, cancelToken);
        if (await _sha256Of(file) == package.sha256) {
          _verifiedSha256 = package.sha256;
          return file;
        }
        await file.delete();
        error = mismatch = PackageMismatchException('安装包的 sha256 和清单不一致: $url');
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
      if (stalled == 3) throw mismatch ?? error;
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

  /// 系统是否允许这个 App 安装应用。Windows 没有这一项。
  Future<bool> canInstall() async => Platform.isWindows || (await _channel.invokeMethod<bool>('canInstallApk') ?? false);

  /// 打开系统的「安装未知应用」设置页；设备没有这一页时抛出异常。
  Future<void> openInstallSettings() => _channel.invokeMethod<void>('openInstallSettings');

  /// 安卓：打开系统的安装界面。Windows：启动安装程序，管理员确认通过后 App 退出，装好再打开。
  Future<void> install(File package) async {
    if (_verifySums == null) return _channel.invokeMethod<void>('installApk', {'path': package.path});
    // 下载好以后可能过了很久才点「安装」，启动前再核对一次
    if (await _sha256Of(package) != _verifiedSha256) throw const PackageMismatchException('安装包和核对过的不一样');
    await (_windowsInstaller ??= WindowsInstaller()).run(package);
  }

  /// Windows：SHA256SUMS 的签名对得上，并且里面这个安装包的 sha256 和清单写的一样，才算是本项目发布的。
  /// 文件名里带着版本号，所以拿旧版本的 SHA256SUMS 冒充不了。先从下载站取，不行再从 GitHub 取。
  Future<void> _checkSource(_Package package, CancelToken? cancelToken) async {
    Object? error;
    for (final url in [package.url, package.githubUrl]) {
      try {
        final sums = await _readBytes(Uri.parse(url).resolve('SHA256SUMS'), cancelToken);
        final signature = await _readBytes(Uri.parse(url).resolve('SHA256SUMS.sig'), cancelToken);
        if (!_verifySums!(sums, signature)) throw const PackageMismatchException('SHA256SUMS 的签名不对');
        if (!const LineSplitter().convert(utf8.decode(sums)).contains('${package.sha256}  ${package.name}')) {
          throw PackageMismatchException('SHA256SUMS 里没有 ${package.name}，或 sha256 和清单不一致');
        }
        return;
      } catch (e) {
        if (cancelToken?.isCancelled ?? false) rethrow;
        AppLogger.w('核对安装包来源失败: $url', error: e);
        // 有一处的内容不对，就说内容不对
        if (error is! PackageMismatchException) error = e;
      }
    }
    throw error!;
  }

  Future<List<int>> _readBytes(Uri url, CancelToken? cancelToken) async =>
      (await _get<List<int>>(url, ResponseType.bytes, cancelToken, retryMissing: false))!;

  Future<_Package> _fetchPackage(String tag, CancelToken? cancelToken) async {
    final manifest = jsonDecode(await _get<String>(Uri.parse(_manifestUrl), ResponseType.plain, cancelToken) ?? '');
    // 撤回的版本仍留在 versions 里，所以要看 latest
    if (manifest case {'latest': final String latest, 'versions': final List<dynamic> versions} when latest == tag) {
      // 不拿 universal 代替：它的 versionCode 比 arm64 包小，系统会当成降级，装不上
      final name = _verifySums == null ? 'ClashSing-Android-$tag-$_abi.apk' : 'ClashSing-Windows-$tag-x64.exe';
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
    throw FormatException('下载站没有 $tag 的安装包（${_abi ?? 'Windows'}）');
  }

  /// 取一个小文件，出错时最多取 3 次；[retryMissing] 为 false 时，对方说没有这个文件（404）就不再取。
  Future<T?> _get<T>(Uri url, ResponseType type, CancelToken? cancelToken, {bool retryMissing = true}) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final resp = await _dio.getUri<T>(
          url,
          cancelToken: cancelToken,
          options: Options(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
            headers: {'User-Agent': _userAgent()},
            responseType: type,
          ),
        );
        return resp.data;
      } on DioException catch (e) {
        final missing = !retryMissing && e.response?.statusCode == HttpStatus.notFound;
        if (attempt == 3 || missing || (cancelToken?.isCancelled ?? false)) rethrow;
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
